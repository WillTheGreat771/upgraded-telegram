"""
Step 1: Enhance Deproved 1K Minecraft PvP item, icon, HUD, and particle textures.
Rules:
  - Read strictly from C:\\Users\\fashi\\Documents\\FFA Game Textures\\assets\\minecraft\\textures (and pack.png).
  - Never alter pixel shapes or art; boost saturation & brightness slightly on pixels with luminance >= 36
    so dark pixel outlines stay crisp black while colors pop like classic Minecraft.
  - Output crisp NEAREST-upscaled PNGs into C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\textures\\.
  - Also writes a non-uploaded contact sheet _preview_pvp_items.png into the scratch directory for visual check.
"""
from __future__ import annotations

import os
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance

PACK_ROOT = r"C:\Users\fashi\Documents\FFA Game Textures"
TEX_ROOT = os.path.join(PACK_ROOT, "assets", "minecraft", "textures")
OUT_DIR = os.path.join(PACK_ROOT, "build", "assets", "textures")
SCRATCH_PREVIEW = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\_preview_pvp_items.png"

os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(os.path.dirname(SCRATCH_PREVIEW), exist_ok=True)


def enhance_rgba(
    img: Image.Image,
    sat: float = 1.32,
    bright: float = 1.12,
    lum_thresh: float = 36.0,
    max_rgb: int = 248,
    alpha_binary: bool = False,
) -> Image.Image:
    rgba = img.convert("RGBA")
    arr_orig = np.array(rgba, dtype=np.uint8)
    rgb = rgba.convert("RGB")
    if sat != 1.0:
        rgb = ImageEnhance.Color(rgb).enhance(sat)
    if bright != 1.0:
        rgb = ImageEnhance.Brightness(rgb).enhance(bright)
    arr_enh = np.clip(np.array(rgb, dtype=np.float32), 0, max_rgb).astype(np.uint8)

    # Keep dark pixel-art outlines crisp (luminance < lum_thresh remains untouched)
    lum = (
        0.299 * arr_orig[:, :, 0].astype(np.float32)
        + 0.587 * arr_orig[:, :, 1].astype(np.float32)
        + 0.114 * arr_orig[:, :, 2].astype(np.float32)
    )
    mask = (arr_orig[:, :, 3] > 0) & (lum >= lum_thresh)
    out = arr_orig.copy()
    for ch in range(3):
        out[:, :, ch] = np.where(mask, arr_enh[:, :, ch], arr_orig[:, :, ch])
    if alpha_binary:
        out[:, :, 3] = np.where(arr_orig[:, :, 3] >= 128, 255, 0).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def save_upscaled(img: Image.Image, out_name: str, size: tuple[int, int]) -> Image.Image:
    res = img.resize(size, Image.Resampling.NEAREST)
    res.save(os.path.join(OUT_DIR, out_name), "PNG")
    return res


def load_tex(rel_path: str) -> Image.Image:
    full = os.path.join(TEX_ROOT, rel_path.replace("/", os.sep))
    if not os.path.exists(full):
        raise FileNotFoundError(f"Missing pack texture: {full}")
    return Image.open(full).convert("RGBA")


def build_splash_potion() -> Image.Image:
    base = load_tex("item/splash_potion.png")
    overlay = load_tex("item/potion_overlay.png")
    # Tint potion liquid overlay ruby-red RGB(238, 36, 48) matching Sword.webp healing potion
    ov_arr = np.array(overlay, dtype=np.float32)
    tint = np.array([238.0 / 255.0, 36.0 / 255.0, 48.0 / 255.0], dtype=np.float32)
    ov_arr[:, :, :3] = np.clip(ov_arr[:, :, :3] * tint * 1.18, 0, 255)
    tinted_ov = Image.fromarray(ov_arr.astype(np.uint8), mode="RGBA")

    comp = Image.new("RGBA", base.size, (0, 0, 0, 0))
    comp.alpha_composite(tinted_ov)
    comp.alpha_composite(base)
    return enhance_rgba(comp, sat=1.32, bright=1.12, lum_thresh=36.0, alpha_binary=True)


def build_shield_icon(shield_base: Image.Image) -> Image.Image:
    # Crop the front plate [1..13, 1..23] from the 64x64 Minecraft shield texture
    crop = shield_base.crop((1, 1, 13, 23))  # 12x22
    # Pad onto square 26x26 transparent canvas with crisp 1px dark border around plate
    canvas = Image.new("RGBA", (26, 26), (0, 0, 0, 0))
    ox, oy = (26 - crop.width) // 2, (26 - crop.height) // 2
    border_col = (24, 18, 12, 255)
    cd = ImageDraw.Draw(canvas)
    cd.rectangle([ox - 1, oy - 1, ox + crop.width, oy + crop.height], fill=border_col)
    canvas.alpha_composite(crop, (ox, oy))
    return canvas


def main() -> None:
    preview_items: list[tuple[str, Image.Image]] = []

    # 1. 14 3D-Item Textures (256x256 NEAREST)
    item_specs = [
        ("diamond_sword", "item/diamond_sword.png", 1.32, 1.12, 36.0),
        ("netherite_sword", "item/netherite_sword.png", 1.35, 1.22, 24.0),
        ("iron_sword", "item/iron_sword.png", 1.32, 1.12, 36.0),
        ("diamond_axe", "item/diamond_axe.png", 1.32, 1.12, 36.0),
        ("diamond_pickaxe", "item/diamond_pickaxe.png", 1.32, 1.12, 36.0),
        ("diamond_shovel", "item/diamond_shovel.png", 1.32, 1.12, 36.0),
        ("diamond_hoe", "item/diamond_hoe.png", 1.32, 1.12, 36.0),
        ("ender_pearl", "item/ender_pearl.png", 1.32, 1.12, 36.0),
        ("bow", "item/bow.png", 1.32, 1.12, 36.0),
        ("totem_of_undying", "item/totem_of_undying.png", 1.32, 1.12, 36.0),
        ("water_bucket", "item/water_bucket.png", 1.32, 1.12, 36.0),
        ("golden_apple", "item/golden_apple.png", 1.32, 1.12, 36.0),
    ]
    for item_id, rel, sat, br, lt in item_specs:
        raw = load_tex(rel)
        enh = enhance_rgba(raw, sat=sat, bright=br, lum_thresh=lt, alpha_binary=(item_id != "ender_pearl"))
        up = save_upscaled(enh, f"PvP_{item_id}.png", (256, 256))
        preview_items.append((item_id, up))

    # Splash Potion (composited ruby-red healing liquid)
    pot = build_splash_potion()
    pot_up = save_upscaled(pot, "PvP_splash_potion.png", (256, 256))
    preview_items.append(("splash_potion", pot_up))

    # Shield 3D texture (entity/shield/shield_base_nopattern.png)
    shield_raw = load_tex("entity/shield/shield_base_nopattern.png")
    shield_enh = enhance_rgba(shield_raw, sat=1.32, bright=1.12, lum_thresh=36.0, alpha_binary=True)
    save_upscaled(shield_enh, "PvP_shield_tex.png", (256, 256))

    # 2. 6 UI-Only Item Icons (256x256 NEAREST)
    shield_icon = build_shield_icon(shield_enh)
    shield_icon_up = save_upscaled(shield_icon, "PvP_shield_icon.png", (256, 256))
    preview_items.append(("shield_icon", shield_icon_up))

    ui_only_specs = [
        ("arrow", "item/arrow.png"),
        ("diamond_helmet", "item/diamond_helmet.png"),
        ("diamond_chestplate", "item/diamond_chestplate.png"),
        ("diamond_leggings", "item/diamond_leggings.png"),
        ("diamond_boots", "item/diamond_boots.png"),
    ]
    for item_id, rel in ui_only_specs:
        raw = load_tex(rel)
        enh = enhance_rgba(raw, sat=1.32, bright=1.12, lum_thresh=36.0, alpha_binary=True)
        up = save_upscaled(enh, f"PvP_{item_id}.png", (256, 256))
        preview_items.append((item_id, up))

    # 3. 18 HUD & Particle Sprites (NEAREST upscaled)
    hud_specs = [
        ("PvP_HUD_Hotbar.png", "gui/sprites/hud/hotbar.png", (728, 88), 1.0, 1.0, False),
        ("PvP_HUD_HotbarSelect.png", "gui/sprites/hud/hotbar_selection.png", (96, 92), 1.25, 1.06, False),
        ("PvP_HUD_HeartBg.png", "gui/sprites/hud/heart/container.png", (72, 72), 1.0, 1.0, False),
        ("PvP_HUD_HeartFull.png", "gui/sprites/hud/heart/full.png", (72, 72), 1.22, 1.08, False),
        ("PvP_HUD_HeartHalf.png", "gui/sprites/hud/heart/half.png", (72, 72), 1.22, 1.08, False),
        ("PvP_HUD_HeartAbsorb.png", "gui/sprites/hud/heart/absorbing_full.png", (72, 72), 1.22, 1.10, False),
        ("PvP_HUD_ArmorEmpty.png", "gui/sprites/hud/armor_empty.png", (72, 72), 1.0, 1.0, False),
        ("PvP_HUD_ArmorHalf.png", "gui/sprites/hud/armor_half.png", (72, 72), 1.12, 1.06, False),
        ("PvP_HUD_ArmorFull.png", "gui/sprites/hud/armor_full.png", (72, 72), 1.12, 1.06, False),
        ("PvP_HUD_FoodEmpty.png", "gui/sprites/hud/food_empty.png", (72, 72), 1.0, 1.0, False),
        ("PvP_HUD_FoodHalf.png", "gui/sprites/hud/food_half.png", (72, 72), 1.18, 1.08, False),
        ("PvP_HUD_FoodFull.png", "gui/sprites/hud/food_full.png", (72, 72), 1.18, 1.08, False),
        ("PvP_HUD_XPBack.png", "gui/sprites/hud/experience_bar_background.png", (728, 20), 1.0, 1.0, False),
        ("PvP_HUD_XPFill.png", "gui/sprites/hud/experience_bar_progress.png", (728, 20), 1.25, 1.10, False),
        ("PvP_HUD_CritParticle.png", "particle/critical_hit.png", (64, 64), 1.25, 1.12, False),
    ]
    hud_previews: list[tuple[str, Image.Image]] = []
    for out_name, rel, size, sat, br, ab in hud_specs:
        raw = load_tex(rel)
        enh = enhance_rgba(raw, sat=sat, bright=br, lum_thresh=30.0, alpha_binary=ab)
        up = save_upscaled(enh, out_name, size)

    # Crosshair: remove opaque black background so only crisp white crosshair shows
    ch_raw = load_tex("gui/sprites/hud/crosshair.png")
    ch_arr = np.array(ch_raw, dtype=np.uint8)
    ch_lum = 0.299 * ch_arr[:, :, 0] + 0.587 * ch_arr[:, :, 1] + 0.114 * ch_arr[:, :, 2]
    ch_arr[:, :, 3] = np.where(ch_lum >= 32, 255, 0).astype(np.uint8)
    save_upscaled(Image.fromarray(ch_arr), "PvP_HUD_Crosshair.png", (60, 60))

    # Offhand slot frame: pack's hotbar_offhand_left.png is blank, so compose a matching 1-slot frame from hotbar.png
    hb_raw = load_tex("gui/sprites/hud/hotbar.png")
    off_box = Image.new("RGBA", (22, 22), (0, 0, 0, 0))
    off_box.alpha_composite(hb_raw.crop((0, 0, 21, 22)), (0, 0))
    off_box.alpha_composite(hb_raw.crop((181, 0, 182, 22)), (21, 0))
    save_upscaled(off_box, "PvP_HUD_HotbarOffhand.png", (88, 88))

    for out_name, rel, size, sat, br, ab in hud_specs:
        up = Image.open(os.path.join(OUT_DIR, out_name)).convert("RGBA")
        if out_name in {
            "PvP_HUD_HeartFull.png",
            "PvP_HUD_HeartHalf.png",
            "PvP_HUD_HeartAbsorb.png",
            "PvP_HUD_ArmorFull.png",
            "PvP_HUD_FoodFull.png",
            "PvP_HUD_HotbarSelect.png",
            "PvP_HUD_CritParticle.png",
        }:
            hud_previews.append((out_name.replace("PvP_HUD_", "").replace(".png", ""), up))

    # 18th HUD sprite: pack.png Deproved badge
    badge_raw = Image.open(os.path.join(PACK_ROOT, "pack.png")).convert("RGBA")
    badge_up = save_upscaled(badge_raw, "PvP_HUD_DeprovedBadge.png", (128, 128))
    hud_previews.append(("DeprovedBadge", badge_up))

    # Build contact sheet in scratch directory (NOT uploaded)
    cols = 7
    all_cells = preview_items + hud_previews
    rows = (len(all_cells) + cols - 1) // cols
    cell_w, cell_h = 128, 144
    sheet = Image.new("RGBA", (cols * cell_w, rows * cell_h + 76), (34, 38, 46, 255))
    draw = ImageDraw.Draw(sheet)
    for idx, (label, im) in enumerate(all_cells):
        r, c = divmod(idx, cols)
        x0, y0 = c * cell_w, r * cell_h
        draw.rectangle([x0 + 4, y0 + 4, x0 + cell_w - 4, y0 + cell_h - 4], fill=(52, 58, 70, 255), outline=(88, 98, 118, 255))
        thumb = im.resize((96, 96), Image.Resampling.NEAREST)
        sheet.alpha_composite(thumb, (x0 + 16, y0 + 12))
        draw.text((x0 + 8, y0 + 114), label[:16], fill=(240, 244, 252, 255))

    # Show hotbar + XP bar strips at the bottom of the contact sheet
    hb = Image.open(os.path.join(OUT_DIR, "PvP_HUD_Hotbar.png")).convert("RGBA").resize((460, 56), Image.Resampling.NEAREST)
    xpb = Image.open(os.path.join(OUT_DIR, "PvP_HUD_XPFill.png")).convert("RGBA").resize((400, 12), Image.Resampling.NEAREST)
    by = rows * cell_h + 10
    sheet.alpha_composite(hb, (12, by))
    sheet.alpha_composite(xpb, (484, by + 22))
    sheet.save(SCRATCH_PREVIEW, "PNG")

    print(f"[DONE] Wrote 38 PvP PNGs to {OUT_DIR}")
    print(f"[PREVIEW] Contact sheet saved to {SCRATCH_PREVIEW}")


if __name__ == "__main__":
    main()
