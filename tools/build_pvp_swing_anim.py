"""
Step 2b: Build R15 Minecraft-style snappy sword swing KeyframeSequence (.rbxmx).
Reuses the exact verified XML schema & Euler YXZ math from build_motion_plus_anims.py.
Output: C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\animations\\MotionPlus_SwordSwing.rbxmx
"""
from __future__ import annotations

import os
import sys
import xml.etree.ElementTree as ET
from xml.dom import minidom

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_motion_plus_anims as mpa

OUT_PATH = os.path.join(mpa.OUT_ANIM_DIR, "MotionPlus_SwordSwing.rbxmx")


def build_keyframe(parent_el, time_sec: float, name: str, poses: dict[str, tuple[float, float, float, float, float, float]]):
    kf = ET.SubElement(parent_el, "Item", {"class": "Keyframe"})
    props = ET.SubElement(kf, "Properties")
    nm = ET.SubElement(props, "string", {"name": "Name"})
    nm.text = name
    tm = ET.SubElement(props, "float", {"name": "Time"})
    tm.text = f"{time_sec:.4f}"

    def add_node(parent, part_name: str, weight: float = 1.0):
        cf = poses.get(part_name, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
        return mpa.add_pose_elem(parent, part_name, cf, weight)

    hrp = add_node(kf, "HumanoidRootPart", 0.0)
    lt = add_node(hrp, "LowerTorso", 1.0)
    ut = add_node(lt, "UpperTorso", 1.0)
    add_node(ut, "Head", 0.35)
    rua = add_node(ut, "RightUpperArm", 1.0)
    rla = add_node(rua, "RightLowerArm", 1.0)
    add_node(rla, "RightHand", 1.0)
    lua = add_node(ut, "LeftUpperArm", 0.45)
    lla = add_node(lua, "LeftLowerArm", 0.45)
    add_node(lla, "LeftHand", 0.45)


def main() -> None:
    root = ET.Element("roblox", {
        "xmlns:xmime": "http://www.w3.org/2005/05/xmlmime",
        "xmlns:xsi": "http://www.w3.org/2001/XMLSchema-instance",
        "xsi:noNamespaceSchemaLocation": "http://www.roblox.com/roblox.xsd",
        "version": "4",
    })
    ks = ET.SubElement(root, "Item", {"class": "KeyframeSequence"})
    props = ET.SubElement(ks, "Properties")
    ET.SubElement(props, "bool", {"name": "Loop"}).text = "false"
    ET.SubElement(props, "string", {"name": "Name"}).text = "MotionPlus_SwordSwing"
    ET.SubElement(props, "token", {"name": "Priority"}).text = str(mpa.PRIORITY_ACTION)

    # 0.28s snappy diagonal Minecraft slash with subtle UpperTorso follow-through
    keyframes = [
        (0.00, "Start", {
            "UpperTorso": (0, 0, 0, 0, 0, 0),
            "RightUpperArm": (0, 0, 0, 12, 0, 8),
            "RightLowerArm": (0, 0, 0, 18, 0, 0),
            "RightHand": (0, 0, 0, 0, 0, 0),
            "LeftUpperArm": (0, 0, 0, 10, 0, -8),
        }),
        (0.06, "WindupStrike", {
            "UpperTorso": (0, 0, 0, -4, -10, 0),
            "RightUpperArm": (0, 0, 0, 88, -14, 24),
            "RightLowerArm": (0, 0, 0, 26, 0, 0),
            "RightHand": (0, 0, 0, -14, 0, 0),
            "LeftUpperArm": (0, 0, 0, 22, 8, -12),
        }),
        (0.13, "SlashImpact", {
            "UpperTorso": (0, 0, 0, -8, 18, 0),
            "RightUpperArm": (0, 0, 0, 44, 38, -22),
            "RightLowerArm": (0, 0, 0, 40, 0, 0),
            "RightHand": (0, 0, 0, -28, 12, 8),
            "LeftUpperArm": (0, 0, 0, -14, -8, -10),
        }),
        (0.20, "FollowThrough", {
            "UpperTorso": (0, 0, 0, -4, 10, 0),
            "RightUpperArm": (0, 0, 0, 28, 20, -6),
            "RightLowerArm": (0, 0, 0, 24, 0, 0),
            "RightHand": (0, 0, 0, -10, 0, 0),
            "LeftUpperArm": (0, 0, 0, 4, 0, -8),
        }),
        (0.28, "Recover", {
            "UpperTorso": (0, 0, 0, 0, 0, 0),
            "RightUpperArm": (0, 0, 0, 0, 0, 0),
            "RightLowerArm": (0, 0, 0, 0, 0, 0),
            "RightHand": (0, 0, 0, 0, 0, 0),
            "LeftUpperArm": (0, 0, 0, 0, 0, 0),
        }),
    ]
    for t, nm, poses in keyframes:
        build_keyframe(ks, t, nm, poses)

    raw_xml = ET.tostring(root, encoding="utf-8")
    pretty = minidom.parseString(raw_xml).toprettyxml(indent="  ")
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        f.write(pretty)
    print(f"[DONE] Wrote {OUT_PATH} ({len(pretty)} bytes, 5 keyframes, 0.28s, Action priority)")


if __name__ == "__main__":
    main()
