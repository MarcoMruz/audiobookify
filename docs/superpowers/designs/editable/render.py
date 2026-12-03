"""Render an HTML design in headless Chrome at device size and pair it with the real screenshot."""
import subprocess, sys, os
from PIL import Image

CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'


def render(html_path, png_path, width=402, height=874, scale=3):
    subprocess.run([CHROME, '--headless=new', '--hide-scrollbars', '--disable-gpu', f'--force-device-scale-factor={scale}',
                    f'--window-size={width},{height}', f'--screenshot={png_path}', 'file://' + os.path.abspath(html_path)],
                   check=True, capture_output=True)


def pair(real, made, out, label_h=0):
    a, b = Image.open(real).convert('RGB'), Image.open(made).convert('RGB')
    b = b.resize(a.size)
    w, h = a.size
    s = Image.new('RGB', (w * 2 + 20, h), 'white')
    s.paste(a, (0, 0)); s.paste(b, (w + 20, 0))
    s.thumbnail((1400, 1400))
    s.save(out, quality=85)


if __name__ == '__main__':
    render(sys.argv[1], sys.argv[2])
