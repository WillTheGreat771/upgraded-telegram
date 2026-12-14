import math
import os
import xml.etree.ElementTree as ET
from xml.dom import minidom

OUT_ANIM_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\animations"
os.makedirs(OUT_ANIM_DIR, exist_ok=True)

# Verified Roblox Enum values from Working ffa Studio:
PRIORITY_IDLE = 0
PRIORITY_MOVEMENT = 1
PRIORITY_ACTION = 2

EASING_LINEAR = 0
EASING_INOUT = 2

# 1 Minecraft pixel ~= 0.18 studs on a ~5-stud R15 rig
PX_TO_STUD = 0.14


def euler_yxz_to_mat(rx_deg: float, ry_deg: float, rz_deg: float):
    """
    Roblox CFrame.fromEulerAnglesYXZ(rx, ry, rz) rotation matrix (Y * X * Z).
    Axes in Roblox R15 Motor6D joint space (character facing -Z, +Y up, +X right):
      - UpperArm / UpperLeg: +rx swings limb FORWARD (-Z), -rx BACKWARD (+Z).
      - LowerArm (elbow): +rx flexes forearm FORWARD/UP.
      - LowerLeg (knee): -rx flexes shin BACKWARD.
      - LowerTorso / UpperTorso / Head: -rx tilts/pitches FORWARD, +rx tilts BACKWARD.
      - UpperArm: +rz abducts RIGHT (+X), -rz abducts LEFT (-X).
      - +ry turns counterclockwise looking from +Y (turns -Z toward -X/left).
    """
    ax = math.radians(rx_deg)
    ay = math.radians(ry_deg)
    az = math.radians(rz_deg)

    cx, sx = math.cos(ax), math.sin(ax)
    cy, sy = math.cos(ay), math.sin(ay)
    cz, sz = math.cos(az), math.sin(az)

    # Ry * Rx * Rz
    r00 = cy * cz + sy * sx * sz
    r01 = -cy * sz + sy * sx * cz
    r02 = sy * cx

    r10 = cx * sz
    r11 = cx * cz
    r12 = -sx

    r20 = -sy * cz + cy * sx * sz
    r21 = sy * sz + cy * sx * cz
    r22 = cy * cx

    return (r00, r01, r02, r10, r11, r12, r20, r21, r22)


def add_pose_elem(parent_el, name: str, cframe_tuple=(0.0, 0.0, 0.0, 0.0, 0.0, 0.0), weight: float = 1.0):
    px, py, pz, rx, ry, rz = cframe_tuple
    r00, r01, r02, r10, r11, r12, r20, r21, r22 = euler_yxz_to_mat(rx, ry, rz)

    pose = ET.SubElement(parent_el, "Item", {"class": "Pose"})
    props = ET.SubElement(pose, "Properties")

    cf = ET.SubElement(props, "CoordinateFrame", {"name": "CFrame"})
    for tag, val in [
        ("X", px), ("Y", py), ("Z", pz),
        ("R00", r00), ("R01", r01), ("R02", r02),
        ("R10", r10), ("R11", r11), ("R12", r12),
        ("R20", r20), ("R21", r21), ("R22", r22),
    ]:
        el = ET.SubElement(cf, tag)
        el.text = f"{val:.6f}"

    ed = ET.SubElement(props, "token", {"name": "EasingDirection"})
    ed.text = str(EASING_INOUT)
    es = ET.SubElement(props, "token", {"name": "EasingStyle"})
    es.text = str(EASING_LINEAR)
    nm = ET.SubElement(props, "string", {"name": "Name"})
    nm.text = name
    wt = ET.SubElement(props, "float", {"name": "Weight"})
    wt.text = f"{weight:.4f}"
    return pose


def write_rbxmx(filepath: str, name: str, loop: bool, priority: int, frames: list) -> None:
    """
    frames: list of (time_sec, joint_dict) where joint_dict maps joint_name -> (px, py, pz, rx, ry, rz)
    """
    root = ET.Element("roblox", {"version": "4"})
    kfs = ET.SubElement(root, "Item", {"class": "KeyframeSequence"})
    props = ET.SubElement(kfs, "Properties")

    b_loop = ET.SubElement(props, "bool", {"name": "Loop"})
    b_loop.text = "true" if loop else "false"
    s_name = ET.SubElement(props, "string", {"name": "Name"})
    s_name.text = name
    t_prio = ET.SubElement(props, "token", {"name": "Priority"})
    t_prio.text = str(priority)

    for idx, (t_sec, joints) in enumerate(frames):
        kf = ET.SubElement(kfs, "Item", {"class": "Keyframe"})
        kf_props = ET.SubElement(kf, "Properties")
        kf_name = ET.SubElement(kf_props, "string", {"name": "Name"})
        kf_name.text = f"KF_{idx}"
        kf_time = ET.SubElement(kf_props, "float", {"name": "Time"})
        kf_time.text = f"{t_sec:.4f}"

        z = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        hrp = add_pose_elem(kf, "HumanoidRootPart", z, weight=0.0)
        lt = add_pose_elem(hrp, "LowerTorso", joints.get("LowerTorso", z), weight=1.0)
        ut = add_pose_elem(lt, "UpperTorso", joints.get("UpperTorso", z), weight=1.0)
        add_pose_elem(ut, "Head", joints.get("Head", z), weight=1.0)

        lua = add_pose_elem(ut, "LeftUpperArm", joints.get("LeftUpperArm", z), weight=1.0)
        lla = add_pose_elem(lua, "LeftLowerArm", joints.get("LeftLowerArm", z), weight=1.0)
        add_pose_elem(lla, "LeftHand", joints.get("LeftHand", z), weight=1.0)

        rua = add_pose_elem(ut, "RightUpperArm", joints.get("RightUpperArm", z), weight=1.0)
        rla = add_pose_elem(rua, "RightLowerArm", joints.get("RightLowerArm", z), weight=1.0)
        add_pose_elem(rla, "RightHand", joints.get("RightHand", z), weight=1.0)

        lul = add_pose_elem(lt, "LeftUpperLeg", joints.get("LeftUpperLeg", z), weight=1.0)
        lll = add_pose_elem(lul, "LeftLowerLeg", joints.get("LeftLowerLeg", z), weight=1.0)
        add_pose_elem(lll, "LeftFoot", joints.get("LeftFoot", z), weight=1.0)

        rul = add_pose_elem(lt, "RightUpperLeg", joints.get("RightUpperLeg", z), weight=1.0)
        rll = add_pose_elem(rul, "RightLowerLeg", joints.get("RightLowerLeg", z), weight=1.0)
        add_pose_elem(rll, "RightFoot", joints.get("RightFoot", z), weight=1.0)

    xml_str = minidom.parseString(ET.tostring(root, encoding="utf-8")).toprettyxml(indent="  ")
    with open(filepath, "w", encoding="utf-8") as f:
        f.write(xml_str)
    print(f"[ANIM] {name} -> {filepath} ({len(frames)} keyframes, dur={frames[-1][0]:.2f}s, loop={loop})")


def deg_sin(deg: float) -> float:
    return math.sin(math.radians(deg))


def deg_cos(deg: float) -> float:
    return math.cos(math.radians(deg))


def clamp(v: float, lo: float, hi: float) -> float:
    return lo if v < lo else (hi if v > hi else v)


def sample_idle():
    """
    Motion+ still curves (2.0s crisp loop):
      - UpperTorso gentle breathing bob & micro sway
      - Arms hanging with 6 deg outward flare + +-3 deg breathing
      - Grounded athletic toe-out (+-6 deg Y, +-3 deg Z)
    """
    dur = 2.0
    n = 24
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        ang = u * 360.0
        breath = deg_sin(ang)
        lt_y = deg_sin(ang - 22.5) * (0.125 * PX_TO_STUD)
        r_arm_x = breath * 3.0
        l_arm_x = -breath * 3.0
        arm_z = -deg_cos(ang) * 2.5

        j = {
            "LowerTorso": (0.0, lt_y, 0.0, -1.5, 0.0, 0.0),
            "UpperTorso": (0.0, 0.0, 0.0, -1.0 + breath * 1.2, 0.0, 0.0),
            "Head": (0.0, 0.0, 0.0, 1.5 - breath * 1.2, 0.0, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, r_arm_x, 0.0, 6.0 + arm_z),
            "RightLowerArm": (0.0, 0.0, 0.0, 8.0 + breath * 2.0, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, l_arm_x, 0.0, -6.0 - arm_z),
            "LeftLowerArm": (0.0, 0.0, 0.0, 8.0 - breath * 2.0, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, 2.0, 6.0, -3.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, -4.0, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, -2.0, -6.0, 3.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, -4.0, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_walk():
    """
    Motion+ walk cycle (0.80s full 2-step loop):
      - Legs: +-40 deg swing, knee bend on trailing pass, lifted foot arc
      - Arms: +-25 deg opposite swing with 12.25 deg lag & natural elbow bend
      - UpperTorso: +-10 deg Y twist, -2.5 deg forward lean bob
      - Head: counter-yaw & counter-pitch stabilization
    """
    dur = 0.80
    n = 24
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        ph = u * 360.0  # 1 full walk cycle (2 steps)

        # In Motion+: leftLeg.rx = sin(ph)*40, rightLeg.rx = -sin(ph)*40
        # When sin(ph) < 0 in Bedrock -> forward; map forward to +rx in Roblox (+40 deg)
        l_leg_x = -deg_sin(ph) * 40.0 + 4.0
        r_leg_x = deg_sin(ph) * 40.0 + 4.0
        l_knee = -max(0.0, deg_cos(ph)) * 34.0 - 4.0
        r_knee = -max(0.0, -deg_cos(ph)) * 34.0 - 4.0

        # Opposite arms with Motion+ 12.25 deg lag
        l_arm_x = deg_sin(ph - 12.25) * 26.0
        r_arm_x = -deg_sin(ph - 12.25) * 26.0
        l_elbow = 10.0 + max(0.0, l_arm_x) * 0.35
        r_elbow = 10.0 + max(0.0, r_arm_x) * 0.35

        # Double-frequency vertical bounce & waist twist
        bob_y = (deg_sin(2.0 * ph) * 0.25 - 0.15) * PX_TO_STUD
        sway_x = deg_sin(ph) * (0.15 * PX_TO_STUD)
        torso_yaw = deg_sin(ph - 22.5) * 10.0
        torso_pitch = -4.0 - deg_cos(2.0 * ph) * 2.5

        j = {
            "LowerTorso": (sway_x, bob_y, 0.0, -2.0, torso_yaw * 0.35, 0.0),
            "UpperTorso": (0.0, 0.0, 0.0, torso_pitch, torso_yaw * 0.65, 0.0),
            "Head": (0.0, 0.0, 0.0, -torso_pitch * 0.5 + deg_cos(2.0 * ph) * 2.0, -torso_yaw * 0.8, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, r_arm_x, deg_sin(ph) * 4.0, 8.0),
            "RightLowerArm": (0.0, 0.0, 0.0, r_elbow, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, l_arm_x, deg_sin(ph) * 4.0, -8.0),
            "LeftLowerArm": (0.0, 0.0, 0.0, l_elbow, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, l_leg_x, 0.0, -2.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, l_knee, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, r_leg_x, 0.0, 2.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, r_knee, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_run():
    """
    Motion+ sprint cycle (0.56s full 2-step loop):
      - Forward lean (+10 deg pitch forward -> -10 rx in Roblox)
      - Legs: 60 deg sprint swing with -15 deg athletic lean bias & snappy 58 deg knee tuck
      - Arms: +-60 deg forceful pump, ~42 deg elbow bend
      - UpperTorso twist +-16 deg, roll +-4 deg, crisp double-step bounce
    """
    dur = 0.56
    n = 24
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        ph = u * 360.0

        l_leg_x = -deg_sin(ph) * 58.0 - 10.0
        r_leg_x = deg_sin(ph) * 58.0 - 10.0
        l_knee = -max(0.0, deg_cos(ph) + 0.15) * 52.0 - 8.0
        r_knee = -max(0.0, -deg_cos(ph) + 0.15) * 52.0 - 8.0

        l_arm_x = deg_sin(ph - 12.25) * 58.0 + 12.0
        r_arm_x = -deg_sin(ph - 12.25) * 58.0 + 12.0
        l_elbow = 26.0 + max(0.0, l_arm_x) * 0.40
        r_elbow = 26.0 + max(0.0, r_arm_x) * 0.40

        bob_y = deg_sin(2.0 * ph + 22.5) * (0.65 * PX_TO_STUD) - 0.06
        torso_yaw = deg_sin(ph - 22.5) * 16.0
        torso_roll = deg_sin(ph - 22.5) * 4.0

        j = {
            "LowerTorso": (0.0, bob_y, 0.0, -6.0, torso_yaw * 0.3, torso_roll * 0.5),
            "UpperTorso": (0.0, 0.0, 0.0, -8.0 - deg_cos(2.0 * ph) * 3.0, torso_yaw * 0.7, torso_roll * 0.5),
            "Head": (0.0, 0.0, 0.0, 10.0 + deg_cos(2.0 * ph) * 2.5, -torso_yaw * 0.9, -torso_roll * 0.5),
            "RightUpperArm": (0.0, 0.0, 0.0, r_arm_x, 0.0, 9.0),
            "RightLowerArm": (0.0, 0.0, 0.0, r_elbow, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, l_arm_x, 0.0, -9.0),
            "LeftLowerArm": (0.0, 0.0, 0.0, l_elbow, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, l_leg_x, 0.0, -2.5),
            "LeftLowerLeg": (0.0, 0.0, 0.0, l_knee, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, r_leg_x, 0.0, 2.5),
            "RightLowerLeg": (0.0, 0.0, 0.0, r_knee, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_jump():
    """
    Motion+ jump launch (0.42s non-looping action):
      - Scissor leg split (+45 deg forward drive on lead leg, -22.5 deg trail)
      - Opposing arm swing (+45 forward-up / -22.5 trail) + 12.25 deg outward flare
      - Slight crouch-to-extension spring at launch
    """
    dur = 0.42
    n = 14
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        # Quick crouch dip (0..0.15) then crisp airborne extension (0.15..1.0)
        if u < 0.16:
            k = u / 0.16
            dip = -0.22 * math.sin(k * math.pi)
            ext = k * 0.35
        else:
            k = (u - 0.16) / 0.84
            dip = 0.12 * math.sin(k * math.pi * 0.5)
            ext = 0.35 + 0.65 * math.sin(k * math.pi * 0.5)

        j = {
            "LowerTorso": (0.0, dip, 0.0, -4.0 * ext, -4.0 * ext, 0.0),
            "UpperTorso": (0.0, 0.0, 0.0, -6.0 * ext, 5.0 * ext, 0.0),
            "Head": (0.0, 0.0, 0.0, 6.0 * ext, 0.0, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, 48.0 * ext, 0.0, 14.0 * ext + 4.0),
            "RightLowerArm": (0.0, 0.0, 0.0, 26.0 * ext, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, -24.0 * ext, 0.0, -14.0 * ext - 4.0),
            "LeftLowerArm": (0.0, 0.0, 0.0, 18.0 * ext, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, 42.0 * ext, 0.0, -3.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, -48.0 * ext, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, -22.5 * ext, 0.0, 3.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, -16.0 * ext, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_fall():
    """
    Motion+ falling loop (0.60s loop):
      - Arms raised wide (+96 / -96 Z flare) with +-6 deg wind flutter
      - Head tilted slightly down (+18 deg pitch) watching landing blocks
      - Staggered wind-tossed legs (+16 / +28 deg with relaxed knee bend)
    """
    dur = 0.60
    n = 18
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        ph = u * 360.0
        flutter = deg_sin(ph) * 8.0
        flutter2 = deg_cos(ph) * 6.0

        j = {
            "LowerTorso": (0.0, 0.05, 0.0, -8.0, 0.0, flutter * 0.25),
            "UpperTorso": (0.0, 0.0, 0.0, -6.0, flutter * 0.35, 0.0),
            "Head": (0.0, 0.0, 0.0, -14.0, 0.0, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, 14.0 + flutter, 0.0, 96.0 + flutter2),
            "RightLowerArm": (0.0, 0.0, 0.0, 22.0, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, 14.0 - flutter, 0.0, -96.0 - flutter2),
            "LeftLowerArm": (0.0, 0.0, 0.0, 22.0, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, 26.0 + flutter2, 0.0, -5.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, -34.0, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, -12.0 - flutter2, 0.0, 5.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, -22.0, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_climb():
    """
    Motion+ ladder climb loop (0.64s loop):
      - Alternating overhead reach (+95 +- 45 deg X)
      - Alternating knee drive & hip lift
      - Waist counter-twist (+-6 deg) & vertical climb bounce
    """
    dur = 0.64
    n = 20
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        ph = u * 360.0

        r_arm_x = 95.0 + deg_sin(ph) * 42.0
        l_arm_x = 95.0 - deg_sin(ph) * 42.0
        r_elbow = 24.0 + clamp(deg_cos(ph), 0.0, 1.0) * 28.0
        l_elbow = 24.0 + clamp(-deg_cos(ph), 0.0, 1.0) * 28.0

        l_leg_x = 22.0 + clamp(deg_sin(ph), 0.0, 1.0) * 34.0
        r_leg_x = 22.0 + clamp(-deg_sin(ph), 0.0, 1.0) * 34.0
        l_knee = -28.0 - clamp(deg_sin(ph), 0.0, 1.0) * 42.0
        r_knee = -28.0 - clamp(-deg_sin(ph), 0.0, 1.0) * 42.0

        bob_y = -deg_cos(2.0 * ph) * (0.5 * PX_TO_STUD)
        twist = deg_cos(ph + 45.0) * 6.0

        j = {
            "LowerTorso": (0.0, bob_y, 0.0, -4.0, twist * 0.4, 0.0),
            "UpperTorso": (0.0, 0.0, 0.0, -4.0, twist * 0.6, 0.0),
            "Head": (0.0, 0.0, 0.0, 12.0, -twist * 0.5, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, r_arm_x, -10.0, 8.0),
            "RightLowerArm": (0.0, 0.0, 0.0, r_elbow, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, l_arm_x, 10.0, -8.0),
            "LeftLowerArm": (0.0, 0.0, 0.0, l_elbow, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, l_leg_x, 0.0, -3.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, l_knee, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, r_leg_x, 0.0, 3.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, r_knee, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def sample_land():
    """
    Motion+ landing squash & rebound (0.28s non-looping action):
      - Peak compression around t=0.09s followed by smooth spring recovery to neutral at t=0.28s
    """
    dur = 0.28
    n = 12
    frames = []
    for i in range(n + 1):
        u = i / n
        t = u * dur
        # Fast impact, smooth rebound
        squash = math.sin(min(1.0, u / 0.35) * math.pi * 0.5) if u <= 0.35 else math.cos(((u - 0.35) / 0.65) * math.pi * 0.5)
        squash = max(0.0, squash)

        j = {
            "LowerTorso": (0.0, -0.45 * squash, 0.0, -6.0 * squash, 0.0, 0.0),
            "UpperTorso": (0.0, 0.0, 0.0, -14.0 * squash, 0.0, 0.0),
            "Head": (0.0, 0.0, 0.0, 12.0 * squash, 0.0, 0.0),
            "RightUpperArm": (0.0, 0.0, 0.0, -16.0 * squash, 0.0, 22.0 * squash + 6.0),
            "RightLowerArm": (0.0, 0.0, 0.0, 24.0 * squash + 8.0, 0.0, 0.0),
            "LeftUpperArm": (0.0, 0.0, 0.0, -16.0 * squash, 0.0, -22.0 * squash - 6.0),
            "LeftLowerArm": (0.0, 0.0, 0.0, 24.0 * squash + 8.0, 0.0, 0.0),
            "LeftUpperLeg": (0.0, 0.0, 0.0, 28.0 * squash, 5.0, -3.0),
            "LeftLowerLeg": (0.0, 0.0, 0.0, -50.0 * squash, 0.0, 0.0),
            "RightUpperLeg": (0.0, 0.0, 0.0, 28.0 * squash, -5.0, 3.0),
            "RightLowerLeg": (0.0, 0.0, 0.0, -50.0 * squash, 0.0, 0.0),
        }
        frames.append((t, j))
    return dur, frames


def main():
    specs = [
        ("Parkour_Idle", True, PRIORITY_IDLE, sample_idle),
        ("Parkour_Walk", True, PRIORITY_MOVEMENT, sample_walk),
        ("Parkour_Run", True, PRIORITY_MOVEMENT, sample_run),
        ("Parkour_Jump", False, PRIORITY_ACTION, sample_jump),
        ("Parkour_Fall", True, PRIORITY_MOVEMENT, sample_fall),
        ("Parkour_Climb", True, PRIORITY_MOVEMENT, sample_climb),
        ("Parkour_Land", False, PRIORITY_ACTION, sample_land),
    ]
    for name, loop, prio, fn in specs:
        _dur, frames = fn()
        write_rbxmx(os.path.join(OUT_ANIM_DIR, f"{name}.rbxmx"), name, loop, prio, frames)


if __name__ == "__main__":
    main()
