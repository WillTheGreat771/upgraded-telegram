import os
import random
import math
from PIL import Image

OUT_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
os.makedirs(OUT_DIR, exist_ok=True)


def save_16x16_rgba(filename: str, grid_rgba: list) -> None:
    """
    grid_rgba: 16 rows (top row y=0 .. bottom row y=15) of 16 (r, g, b, a) ints.
    Strictly enforces binary alpha {0, 255} and pure RGBA(0,0,0,0) on gaps.
    Upscales 16x using NEAREST -> 256x256 so SurfaceAppearance & Decal render razor-sharp pixel art.
    """
    im16 = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = im16.load()
    alpha_vals = set()
    zero_count = 0
    for y in range(16):
        for x in range(16):
            r, g, b, a = grid_rgba[y][x]
            if a < 128:
                val = (0, 0, 0, 0)
                zero_count += 1
            else:
                val = (max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b))), 255)
            alpha_vals.add(val[3])
            px[x, y] = val

    assert alpha_vals.issubset({0, 255}), f"Non-binary alpha in {filename}: {alpha_vals}"
    out_path = os.path.join(OUT_DIR, filename)
    im256 = im16.resize((256, 256), Image.NEAREST)
    im256.save(out_path, format="PNG")
    pct_trans = (zero_count / 256.0) * 100.0
    print(f"[TEX] {filename}: size={im256.size} alphas={sorted(alpha_vals)} transparent={pct_trans:.1f}%")


def build_leaf_cutout(filename: str, seed: int, palette: list) -> None:
    """
    16x16 crisp binary-alpha leaf cluster (~30% interior transparent gaps).
    Keep corner & border connectivity solid enough so canopy edges look crisp while ~30% gaps reveal interior sky/foliage.
    """
    rng = random.Random(seed)
    # Deterministic organic leaf-cluster mask (1 = solid leaf, 0 = transparent gap)
    # Hand-balanced 16x16 porous foliage stencil (~30.5% transparent = 78 gaps, 178 solid)
    stencil = [
        "##.##..##.##.###",
        "#.####.####..###",
        "##..###.##.####.",
        "##.###.###.##.##",
        ".####.##..###.##",
        "###.##.#.###..##",
        "#.###.##.####.#.",
        "####.##.###.##.#",
        "##.####..##.##.#",
        "##..##.######..#",
        ".####.###.##.###",
        "##.###.##.#.####",
        "####.##..#.#####",
        "#.###..#####.##.",
        "###.##.###.####.",
        "##.#####..##.###",
    ]
    grid = [[(0, 0, 0, 0) for _ in range(16)] for _ in range(16)]
    for y in range(16):
        row = stencil[y]
        for x in range(16):
            if row[x] == ".":
                grid[y][x] = (0, 0, 0, 0)
            else:
                wave = math.sin((x + y * 0.65) * 1.1) * 0.3 + math.cos((x * 0.7 - y) * 1.2) * 0.25
                val = 0.5 + wave * 0.55 + rng.uniform(-0.28, 0.28)
                if val < 0.28:
                    c = palette[0]
                elif val < 0.54:
                    c = palette[1]
                elif val < 0.78:
                    c = palette[2]
                else:
                    c = palette[3]
                grid[y][x] = (c[0], c[1], c[2], 255)
    save_16x16_rgba(filename, grid)


def map_ascii_plant(filename: str, rows: list, cmap: dict) -> None:
    grid = [[(0, 0, 0, 0) for _ in range(16)] for _ in range(16)]
    for y in range(16):
        rstr = rows[y]
        for x in range(16):
            ch = rstr[x]
            if ch == ".":
                grid[y][x] = (0, 0, 0, 0)
            else:
                rgb = cmap[ch]
                grid[y][x] = (rgb[0], rgb[1], rgb[2], 255)
    save_16x16_rgba(filename, grid)


def main():
    # 1 & 2: Brightened 16x16 binary alpha-cutout leaves (~30% transparent gaps)
    spruce_bright = [
        (58, 108, 64),
        (78, 138, 82),
        (104, 170, 100),
        (142, 202, 130),
    ]
    oak_bright = [
        (72, 126, 48),
        (102, 164, 62),
        (136, 198, 74),
        (176, 226, 96),
    ]
    build_leaf_cutout("Leaf_Spruce_Color.png", seed=301, palette=spruce_bright)
    build_leaf_cutout("Leaf_Oak_Color.png", seed=402, palette=oak_bright)

    # 3: Sweet Berry Bush (16x16 RGBA binary alpha, rooted at y=15)
    berry_rows = [
        "................",
        "......##........",
        "....#GHHG#......",
        "...#GRRG##G#....",
        "..#GHHGGGRRG#...",
        "..#DGGHHGGGG#...",
        ".#GGRRGG#GGHG#..",
        ".#DGGGGGGDRRGG#.",
        ".#GHHGG#GGRRG#..",
        "..#DDGGGGGGGG#..",
        "..#G#RGGGHHGD#..",
        "...#DRRG#DGG#...",
        "...##GGGGGG##...",
        ".....#DTGTD#....",
        ".....##TTT##....",
        "......#TTT#.....",
    ]
    map_ascii_plant("Plant_BerryBush.png", berry_rows, {
        "#": (38, 86, 42),
        "D": (48, 106, 52),
        "G": (68, 140, 68),
        "H": (106, 178, 92),
        "R": (222, 42, 54),
        "T": (102, 68, 42),
    })

    # 4: Meadow Grass (16x16 RGBA binary alpha, rooted at y=15)
    grass_rows = [
        "................",
        ".......H........",
        "..H....H....H...",
        "..G...#G....H...",
        "..G#..#G...G#...",
        ".#GG..GG#..GG.#.",
        ".#GG.#GG#.GGG.H.",
        ".DGG.DGG#.GG#G#.",
        ".#GD#GGGG#GG#G..",
        "..GG#GGGGGGG#G..",
        "..DGGGG#GGGGDG..",
        "..#GGGGGGGGGD#..",
        "...DGGGGGGGG#...",
        "...#DDGGGGDD....",
        "....##DDDD#.....",
        "....#######.....",
    ]
    map_ascii_plant("Plant_Grass.png", grass_rows, {
        "#": (54, 114, 42),
        "D": (68, 138, 48),
        "G": (96, 174, 58),
        "H": (146, 214, 82),
    })

    # 5: Woodland Fern (16x16 RGBA binary alpha, rooted at y=15)
    fern_rows = [
        ".......##.......",
        "......#HH#......",
        ".....#GGGG#.....",
        "...#.#GGGG#.#...",
        "..#HG#DGGD#GH#..",
        "...#GGGGGGGG#...",
        ".#..#GGGGGG#..#.",
        "#HG.#DGGGGD#.GH#",
        ".#GGG#GGGG#GGG#.",
        "..#GGGGGGGGGG#..",
        ".#.#DGGGGGGD#.#.",
        "#HGG#GGGGGG#GGH#",
        "..#GG#DDDD#GG#..",
        "...#GG#DD#GG#...",
        ".....##DD##.....",
        "......####......",
    ]
    map_ascii_plant("Plant_Fern.png", fern_rows, {
        "#": (42, 98, 46),
        "D": (58, 128, 56),
        "G": (82, 162, 72),
        "H": (122, 202, 98),
    })

    # 6: Wildflower (vivid coral-red & gold petals + crisp stem rooted at y=15)
    flower_rows = [
        "................",
        ".....PP..PP.....",
        "....PPPPPPPP....",
        "...PPYYCCYYPP...",
        "...PPCCCCCCPP...",
        "....PPYYCCPP....",
        ".....PPPPPP.....",
        ".......GG.......",
        ".......GG.......",
        "....#..GG..#....",
        "....#G.GG.G#....",
        ".....#GGGG#.....",
        "......#GG#......",
        ".......GG.......",
        "......#GG#......",
        "......DDDD......",
    ]
    map_ascii_plant("Plant_Flower.png", flower_rows, {
        "P": (234, 66, 78),
        "C": (255, 224, 92),
        "Y": (244, 154, 48),
        "#": (48, 118, 44),
        "G": (78, 164, 62),
        "D": (42, 96, 38),
    })

    # 7: Golden Wheat (16x16 RGBA binary alpha, rooted at y=15)
    wheat_rows = [
        "..Y.......Y.....",
        "..W..Y....W..Y..",
        "..Y..W....Y..W..",
        ".#W..Y...#W..Y..",
        "..Y.#W....Y.#W..",
        ".#W..Y...#W..Y..",
        "..G.#W....G.#W..",
        "..G..G....G..G..",
        ".DG..G...DG..G..",
        "..G..GD...G..GD.",
        "..G..G....G..G..",
        "..D..G....D..G..",
        "..G..D....G..D..",
        "..D..G....D..G..",
        "..#..#....#..#..",
        "..####....####..",
    ]
    map_ascii_plant("Plant_Wheat.png", wheat_rows, {
        "W": (246, 218, 112),
        "Y": (218, 178, 68),
        "#": (152, 122, 42),
        "G": (146, 152, 54),
        "D": (108, 116, 40),
    })


if __name__ == "__main__":
    main()
