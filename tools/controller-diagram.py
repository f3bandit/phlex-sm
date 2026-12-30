#!/usr/bin/env python3
"""Draws docs/controller.png (the README's controller diagram) and assets/images/controller.png (the app's
fallback when Steam's own Steam Controller drawing isn't on the machine): an original, generic controller
outline with what each button does. Needs rsvg-convert and the Inter font.
Keep the labels in step with qml/screens/ControllerScreen.qml."""
import os, shutil, subprocess, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1920, 1080
BG, PANEL, LINE, TEXT, DIM, FAINT, AMBER = "#0e0e10", "#17171b", "#2a2a31", "#ece8e1", "#8d8a85", "#5c5a57", "#ffb347"
F = "Inter, sans-serif"
cx, cy = 960, 560          # controller centre
out = []
def add(s): out.append(s)

add(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">')
add(f'<rect width="{W}" height="{H}" fill="{BG}"/>')
# title and legend
add(f'<text x="80" y="110" font-family="{F}" font-size="56" font-weight="700" fill="{TEXT}">Controller</text>')
add(f'<circle cx="86" cy="160" r="9" fill="{AMBER}"/><text x="106" y="168" font-family="{F}" font-size="26" font-weight="600" fill="{AMBER}">Menus: while browsing</text>')
add(f'<circle cx="436" cy="160" r="9" fill="{TEXT}"/><text x="456" y="168" font-family="{F}" font-size="26" font-weight="600" fill="{TEXT}">Video: while a video plays</text>')

# ---- the controller (an original drawing: rounded body with two grips)
body = (f"M {cx-250} {cy-150} C {cx-120} {cy-185}, {cx+120} {cy-185}, {cx+250} {cy-150} "
        f"C {cx+330} {cy-130}, {cx+370} {cy-60}, {cx+395} {cy+40} "
        f"C {cx+430} {cy+170}, {cx+420} {cy+270}, {cx+340} {cy+285} "
        f"C {cx+280} {cy+295}, {cx+240} {cy+240}, {cx+200} {cy+170} "
        f"C {cx+170} {cy+120}, {cx+110} {cy+100}, {cx} {cy+100} "
        f"C {cx-110} {cy+100}, {cx-170} {cy+120}, {cx-200} {cy+170} "
        f"C {cx-240} {cy+240}, {cx-280} {cy+295}, {cx-340} {cy+285} "
        f"C {cx-420} {cy+270}, {cx-430} {cy+170}, {cx-395} {cy+40} "
        f"C {cx-370} {cy-60}, {cx-330} {cy-130}, {cx-250} {cy-150} Z")
# shoulders: triggers behind, bumpers in front
for s in (-1, 1):
    x = cx + s * 260
    add(f'<rect x="{x-70}" y="{cy-222}" width="140" height="60" rx="22" fill="{PANEL}" stroke="{LINE}" stroke-width="3"/>')   # trigger
    add(f'<text x="{x}" y="{cy-182}" text-anchor="middle" font-family="{F}" font-size="24" font-weight="700" fill="{DIM}">{"LT" if s < 0 else "RT"}</text>')
add(f'<path d="{body}" fill="{PANEL}" stroke="{LINE}" stroke-width="4"/>')
for s in (-1, 1):
    x = cx + s * 255
    add(f'<rect x="{x-85}" y="{cy-168}" width="170" height="34" rx="16" fill="#1f1f25" stroke="{LINE}" stroke-width="3"/>')     # bumper
    add(f'<text x="{x}" y="{cy-143}" text-anchor="middle" font-family="{F}" font-size="20" font-weight="700" fill="{DIM}">{"LB" if s < 0 else "RB"}</text>')

def stick(x, y, label):
    add(f'<circle cx="{x}" cy="{y}" r="52" fill="#121215" stroke="{LINE}" stroke-width="3"/>')
    add(f'<circle cx="{x}" cy="{y}" r="36" fill="#1f1f25" stroke="{LINE}" stroke-width="2"/>')
    add(f'<text x="{x}" y="{y+8}" text-anchor="middle" font-family="{F}" font-size="20" font-weight="700" fill="{FAINT}">{label}</text>')
LS = (cx-250, cy-60); RS = (cx+130, cy+30); DP = (cx-130, cy+30); FB = (cx+250, cy-60)
stick(*LS, "L"); stick(*RS, "R")
# d-pad
x, y = DP
add(f'<path d="M {x-14} {y-46} h 28 v 32 h 32 v 28 h -32 v 32 h -28 v -32 h -32 v -28 h 32 Z" fill="#1f1f25" stroke="{LINE}" stroke-width="3" stroke-linejoin="round"/>')
# face buttons
fb = {"Y": (0, -48), "X": (-48, 0), "B": (48, 0), "A": (0, 48)}
for k, (dx, dy) in fb.items():
    add(f'<circle cx="{FB[0]+dx}" cy="{FB[1]+dy}" r="24" fill="#1f1f25" stroke="{AMBER if k == "A" else LINE}" stroke-width="3"/>')
    add(f'<text x="{FB[0]+dx}" y="{FB[1]+dy+8}" text-anchor="middle" font-family="{F}" font-size="22" font-weight="700" fill="{TEXT}">{k}</text>')
# view and start
VW = (cx-70, cy-80); ST = (cx+70, cy-80)
for (x, y), lab in ((VW, "View"), (ST, "Start")):
    add(f'<rect x="{x-24}" y="{y-14}" width="48" height="28" rx="14" fill="#1f1f25" stroke="{LINE}" stroke-width="3"/>')
    add(f'<text x="{x}" y="{y+44}" text-anchor="middle" font-family="{F}" font-size="18" font-weight="600" fill="{FAINT}">{lab}</text>')

# ---- labels: (anchor point on the controller, label side, label y, name, browsing, playing)
L = [
    ((cx-260, cy-212), "left", 250, "LT", "—", "Back 10 minutes"),
    ((cx-330, cy-151), "left", 360, "LB", "—", "Previous chapter"),
    ((LS[0]-52, LS[1]), "left", 480, "Left stick", "Move", "Seek ±10 s · volume"),
    ((DP[0]-46, DP[1]), "left", 610, "D-pad", "Move", "Seek (hold: faster) · volume"),
    ((VW[0]-24, VW[1]), "left", 740, "View", "—", "Show or hide the info bar"),
    ((ST[0], ST[1]-14), "right", 200, "Start", "More options · sort and filter", "Playback menu"),
    ((cx+330, cy-192), "right", 305, "RT", "—", "Forward 10 minutes"),
    ((cx+340, cy-151), "right", 410, "RB", "—", "Next chapter"),
    ((FB[0]+24, FB[1]-48), "right", 515, "Y", "—", "Playback menu"),
    ((FB[0]+72, FB[1]), "right", 620, "B", "Back", "Stop"),
    ((FB[0]+24, FB[1]+48), "right", 725, "A", "Select", "Play / pause · skip intro"),
    ((FB[0]-65, FB[1]+17), "right", 830, "X", "Mark episode watched", "Show or hide the info bar"),
]
for (ax, ay), side, ly, name, browse, play in L:
    lx = 470 if side == "left" else 1450
    tx = lx - 20 if side == "left" else lx + 20
    anchor = "end" if side == "left" else "start"
    pts = f"{ax},{ay} {ax},{ly} {lx + 14},{ly}" if name == "Start" else f"{ax},{ay} {lx},{ly} {lx + (-14 if side == 'left' else 14)},{ly}"
    add(f'<polyline points="{pts}" fill="none" stroke="{FAINT}" stroke-width="2"/>')
    add(f'<circle cx="{ax}" cy="{ay}" r="5" fill="{AMBER}"/>')
    add(f'<text x="{tx}" y="{ly-26}" text-anchor="{anchor}" font-family="{F}" font-size="26" font-weight="700" fill="{TEXT}">{name}</text>')
    add(f'<text x="{tx}" y="{ly+6}" text-anchor="{anchor}" font-family="{F}" font-size="22" font-weight="500" fill="{AMBER if browse != "—" else FAINT}"><tspan font-weight="700" fill="{DIM}">Menus:</tspan><tspan dx="10">{browse if browse != "—" else "Not used"}</tspan></text>')
    add(f'<text x="{tx}" y="{ly+36}" text-anchor="{anchor}" font-family="{F}" font-size="22" font-weight="500" fill="{TEXT}"><tspan font-weight="700" fill="{DIM}">Video:</tspan><tspan dx="10">{play}</tspan></text>')

add(f'<text x="{W/2}" y="{H-50}" text-anchor="middle" font-family="{F}" font-size="22" fill="{DIM}">B goes back everywhere · in the "Up next" countdown, A plays now and any other button cancels</text>')
add('</svg>')

svg = os.path.join(tempfile.mkdtemp(), "controller.svg")
open(svg, "w").write("\n".join(out))
png = os.path.join(ROOT, "docs", "controller.png")
subprocess.run(["rsvg-convert", "-w", str(W), svg, "-o", png], check=True)
shutil.copy(png, os.path.join(ROOT, "assets", "images", "controller.png"))
print("wrote", png, "and assets/images/controller.png")
