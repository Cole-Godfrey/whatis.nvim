# for kitty: marks the values on the screen and explains the one you go to, or the one you clicked
import os

from kittens.tui.handler import result_handler
from kitty.utils import which


def main(args):
    pass


@result_handler(no_ui=True)
def handle_result(args, answer, target_window_id, boss):
    window = boss.window_id_map.get(target_window_id)
    wat = which('wat')
    if not wat:
        boss.show_error('whatis', 'wat has to be somewhere in your $PATH')
        return
    command = [wat, '--look']
    at = 'click' in args and window.current_mouse_position()
    if at:
        command.append(f"{at['cell_x']},{at['cell_y']}")
    # apps on macs often don't have the same $PATH as shells, and one version of wat runs in nvim
    path = os.pathsep.join(filter(None, [os.environ.get('PATH'), os.path.dirname(which('nvim') or '')]))
    boss.launch(
        '--type=overlay', f'--source-window=id:{window.id}', f'--next-to=id:{window.id}', f'--env=PATH={path}',
        '--stdin-source=@screen', '--stdin-add-formatting', '--stdin-add-line-wrap-markers', *command,
    )
