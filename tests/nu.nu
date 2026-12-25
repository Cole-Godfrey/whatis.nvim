# tests the parts of whatis.nu that don't need a terminal. run with: nu tests/nu.nu
use std/assert
source ../whatis.nu

def said [line: string] {
  parts $line | each {|part| $'($part.name): ($part.means)' }
}

assert equal (main 1767225600 | get what) 'unix time in seconds'
assert equal (main exit code 137 | get means) 'stopped by signal 9: sigkill, often because memory ran out'
assert equal ('0640' | main | get 'file mode'.owner) 'read, write'
assert equal (main '0 9 * * 1' | get next | length) 3
assert equal (main tar -xzf a.tgz | get '-x') 'takes the files out'
assert error { main nothing like this }

# nushell's own commands
assert equal (said 'ls -la | first 3') [
  'ls: list the filenames, sizes, and modification times of items in a directory'
  '-l: get all available columns for each entry (slower; columns are platform-dependent)'
  '-a: show hidden files'
  'first: return only the first several rows of the input'
]
assert equal (said 'http get https://example.com --headers {a: 1}') [
  'http get: fetch the contents from a URL'
  '--headers: custom headers you want to add'
]
assert equal (said '"a" | str replace --all a b') [
  'str replace: find and replace text in the input string'
  '--all: replace all occurrences of the pattern'
]

# other programs
assert equal (said 'tar -xf a.tar; ^curl -sf http://localhost | from json') [
  'tar: packs files into one archive and takes them out again'
  '-x: takes the files out'
  '-f a.tar: which archive. - is what comes in or goes out'
  'curl: gets or sends data by url'
  '-s: no progress and no errors'
  "-f: an error page counts as a failure (exit code 22) and doesn't get printed"
  'from json: convert JSON text into structured data'
]
assert equal (said 'ls | each {|file| ^du -sh $file.name } | length' | skip 2 | drop 1) [
  'du: shows how much space files and folders take'
  '-s: only a sum for each one'
  '-h: sizes like 4.0K and 2.1G'
]
assert equal (said 'sudo rm -r a o> b.txt') [
  'sudo: runs a command as root'
  'rm: deletes files'
  '-r: folders too, with everything in them'
]
assert equal (said 'nosuchprogram -x') ["nosuchprogram: there's no program with that name"]
assert equal (said '') []

# own ones

def nothing-said [] { 1 }
# says something
def said-something [
  --fast # doesn't wait
] { 1 }
alias shorter = ls -l
assert equal (said 'nothing-said; said-something --fast; shorter') [
  'nothing-said: a custom command'
  'said-something: says something'
  "--fast: doesn't wait"
  'shorter: short for ls -l'
]

assert equal (ended 23 'rsync -a a b') "rsync 23: some files weren't copied, the errors above say which"
assert equal (ended 7 'curl -sf x | from json | get name') "curl 7: couldn't connect, nothing listens there or something blocks it"
assert equal (ended 124 'timeout 1 sleep 3; print done') 'timeout 124: the time was up'
assert equal (ended -1073741819 '^a.exe') '-1073741819: the program touched memory it should not'
assert equal (ended 23 'ls | first 3') ''
assert equal (ended 23 'nosuchprogram') ''

print 'ok'
exit # or else nushell runs the main of whatis.nu too
