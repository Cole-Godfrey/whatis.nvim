// runs the plugin's language server inside of vs code
const vscode = require('vscode')
const { Lua } = require('wasmoon-lua5.1')

const everything = [{ scheme: '*' }]

exports.activate = async (context) => {
  const file = (name) => vscode.Uri.joinPath(context.extensionUri, 'dist', name)
  const wasm = file('lua.wasm')
  const lua = await Lua.create({ customWasmUri: wasm.scheme === 'file' ? wasm.fsPath : wasm.toString(true) })
  await lua.doString(new TextDecoder().decode(await vscode.workspace.fs.readFile(file('whatis.lua'))))
  const talk = lua.global.get('talk')
  const wants = lua.global.get('wants')

  const setting = (name) => vscode.workspace.getConfiguration('whatis').get(name)
  const place = ({ start, end }) => new vscode.Range(start.line, start.character, end.line, end.character)
  const problems = vscode.languages.createDiagnosticCollection('whatis')

  // older versions of a file and logs get explained too, but nobody fixes their comments
  const isFixable = (uri) => !['git', 'output'].includes(uri.scheme)
  const kept = new Set() // files that the command found something in
  const show = ({ uri: name, diagnostics }) => {
    const uri = vscode.Uri.parse(name)
    const wanted = kept.has(name) || (setting('check') && isFixable(uri))
    problems.set(uri, wanted ? diagnostics.map(({ range, message, source }) => {
      const problem = new vscode.Diagnostic(place(range), message, vscode.DiagnosticSeverity.Warning)
      problem.source = source
      return problem
    }) : [])
  }
  const ask = (method, params) => {
    const replies = JSON.parse(talk(JSON.stringify({ id: 1, method, params })))
    for (const reply of replies) if (reply.method === 'textDocument/publishDiagnostics') show(reply.params)
    return replies.find((reply) => reply.id)?.result
  }
  ask('initialize', { capabilities: { textDocument: { publishDiagnostics: {}, hover: { contentFormat: ['markdown'] } } } })

  // what the server knows about, with the version of the text
  const known = new Map()
  const send = (uri, languageId, text) => ask('textDocument/didOpen', { textDocument: { uri, languageId, text } })
  const update = (doc) => {
    const uri = doc.uri.toString()
    if (known.get(uri) !== doc.version) {
      known.set(uri, doc.version)
      const text = doc.getText()
      send(uri, doc.languageId, text.length < 2_000_000 ? text : '')
    }
    return { uri }
  }
  const waiting = new Set()
  let timer
  const later = (doc) => {
    waiting.add(doc)
    clearTimeout(timer)
    timer = setTimeout(() => {
      for (const doc of waiting) doc.isClosed || update(doc)
      waiting.clear()
    }, 300)
  }
  const changed = new vscode.EventEmitter()

  context.subscriptions.push(
    problems,
    changed,
    vscode.workspace.onDidOpenTextDocument((doc) => isFixable(doc.uri) && update(doc)),
    vscode.workspace.onDidChangeTextDocument(({ document }) => isFixable(document.uri) && later(document)),
    vscode.workspace.onDidCloseTextDocument((doc) => {
      const uri = doc.uri.toString()
      if (known.delete(uri) && !kept.has(uri)) ask('textDocument/didClose', { textDocument: { uri } })
    }),
    vscode.workspace.onDidChangeConfiguration((event) => {
      if (!event.affectsConfiguration('whatis')) return
      changed.fire()
      known.clear()
      vscode.workspace.textDocuments.filter((doc) => isFixable(doc.uri)).forEach(update)
    }),

    vscode.languages.registerHoverProvider(everything, {
      provideHover(doc, position) {
        const found = ask('textDocument/hover', { textDocument: update(doc), position })
        return found && new vscode.Hover(new vscode.MarkdownString(found.contents.value), place(found.range))
      },
    }),
    vscode.languages.registerInlayHintsProvider(everything, {
      onDidChangeInlayHints: changed.event,
      provideInlayHints(doc, { start, end }) {
        if (!setting('notes')) return []
        return ask('textDocument/inlayHint', { textDocument: update(doc), range: { start, end } }).map(({ position, label }) => {
          const hint = new vscode.InlayHint(new vscode.Position(position.line, position.character), label)
          hint.paddingLeft = true
          hint.tooltip = label // vs code cuts long ones off
          return hint
        })
      },
    }),
    vscode.languages.registerCodeActionsProvider(everything, {
      provideCodeActions(doc, { start, end }) {
        return ask('textDocument/codeAction', { textDocument: update(doc), range: { start, end } }).map(({ title, edit, diagnostics }) => {
          const action = new vscode.CodeAction(title, vscode.CodeActionKind.QuickFix)
          action.edit = new vscode.WorkspaceEdit()
          for (const { range, newText } of Object.values(edit.changes)[0]) action.edit.replace(doc.uri, place(range), newText)
          action.diagnostics = vscode.languages.getDiagnostics(doc.uri).filter((d) => d.source === 'whatis' && d.message === diagnostics[0].message)
          action.isPreferred = true
          return action
        })
      },
    }, { providedCodeActionKinds: [vscode.CodeActionKind.QuickFix] }),

    vscode.commands.registerCommand('whatis.check', () =>
      vscode.window.withProgress({ location: vscode.ProgressLocation.Notification, title: 'looking for wrong comments', cancellable: true }, async (progress, token) => {
        const open = new Map(vscode.workspace.textDocuments.map((doc) => [doc.uri.toString(), doc]))
        const files = (await vscode.workspace.findFiles('**/*', '**/node_modules/**')).filter((uri) => wants(uri.path))
        let looked = 0, wrong = 0
        for (const uri of files) {
          if (token.isCancellationRequested) return
          const name = uri.toString(), doc = open.get(name)
          const bytes = doc ? undefined : await vscode.workspace.fs.readFile(uri)
          const text = doc ? doc.getText() : bytes.length < 500_000 ? new TextDecoder().decode(bytes) : ''
          if (text && !text.slice(0, 8000).includes('\0')) {
            kept.add(name)
            send(name, doc?.languageId ?? '', text)
            const found = problems.get(uri)?.length ?? 0
            if (!found) kept.delete(name)
            if (!found && !doc) ask('textDocument/didClose', { textDocument: { uri: name } })
            wrong += found
          }
          if (++looked % 100 === 0) progress.report({ message: `${looked} of ${files.length} files`, increment: 10_000 / files.length })
        }
        if (wrong) vscode.commands.executeCommand('workbench.actions.view.problems')
        const count = (n, one) => `${n.toLocaleString('en')} ${one}${n === 1 ? '' : 's'}`
        vscode.window.showInformationMessage(wrong ? `${count(wrong, 'wrong comment')} in ${count(looked, 'file')}` : `no comment in ${count(looked, 'file')} says something else than its value`)
      })),
  )
  vscode.workspace.textDocuments.filter((doc) => isFixable(doc.uri)).forEach(update)
}
