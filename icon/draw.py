#!/usr/bin/env python3
"""Draws the two layers of NimbleTab.icon: a window behind, and one in front with the Tab-key arrow cut out of it."""
import os
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "NimbleTab.icon/Assets/")
def rounded(x, y, w, h, r):
    return (f"M{x+r} {y}H{x+w-r}A{r} {r} 0 0 1 {x+w} {y+r}V{y+h-r}A{r} {r} 0 0 1 {x+w-r} {y+h}"
            f"H{x+r}A{r} {r} 0 0 1 {x} {y+h-r}V{y+r}A{r} {r} 0 0 1 {x+r} {y}Z")
def save(name, path):
    with open(out + name, "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
                f'<path fill="#fff" fill-rule="evenodd" d="{path}"/></svg>')
x, y, w, h = 304, 364, 544, 428                  # front window
t, arm, gap = 30, 92, 28                         # half stroke, arrowhead reach, space before the bar
cy, d = y + h / 2, t / 2 ** .5
bar = x + w - 96 - t                             # centre of the bar
tip, tail = bar - 2 * t - gap, x + 96 + t
inner = tip - t * (1 + 2 ** .5)                  # where the shaft meets the arrowhead
n = lambda *p: " ".join(f"{v:.2f}" for v in p)
arc = f"A{t} {t} 0 0 1 "
arrow = (f"M{n(tail, cy-t)}L{n(inner, cy-t)}L{n(tip-arm-d, cy-arm+d)}{arc}{n(tip-arm+d, cy-arm-d)}L{n(tip+d, cy-d)}{arc}{n(tip+d, cy+d)}"
         f"L{n(tip-arm+d, cy+arm+d)}{arc}{n(tip-arm-d, cy+arm-d)}L{n(inner, cy+t)}L{n(tail, cy+t)}{arc}{n(tail, cy-t)}Z")
save("front.svg", rounded(x, y, w, h, 80) + rounded(bar - t, cy - arm - t, 2 * t, 2 * (arm + t), t) + arrow)
# The back window stops under the front one's frame, so nothing shows through the arrow.
bx, by, bw, bh, r, u = 176, 232, 540, 408, 76, 56
save("back.svg", f"M{bx+r} {by}H{bx+bw-r}A{r} {r} 0 0 1 {bx+bw} {by+r}V{y+u}H{x+u}V{by+bh}H{bx+r}A{r} {r} 0 0 1 {bx} {by+bh-r}V{by+r}A{r} {r} 0 0 1 {bx+r} {by}Z")
