"""Rasterize the hand-authored north-window pose; no synthesis model or external art."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / "assets/characters/demon_girl"
OUT = ROOT / "window_bust"
W, H = 1200, 1040
SIZE = (W, H)
SCALE = .89
ANCHOR = np.array([675, 535])
NECK = np.array([605, 609])
Y, X = np.mgrid[:H, :W]


def src(name):
    art = Image.open(ROOT / f"{name}.png").convert("RGBA")
    art.putalpha(art.getchannel("A").point(lambda x: 0 if x < 19 else x))
    return art


def registered(canvas, art, source_xy=(0, 0)):
    dx, dy = np.round(NECK + (np.array(source_xy) - ANCHOR) * SCALE).astype(int)
    art = art.resize(tuple(round(n * SCALE) for n in art.size), Image.Resampling.LANCZOS)
    canvas.alpha_composite(art, (int(dx), int(dy)))


def shape(path):
    """Sample the explicitly drawn M/L/C paths for fills and brush strokes."""
    pts = []
    for code, *a in path:
        if code in ("M", "L"):
            pts.append(tuple(a))
        elif code == "C":
            x0, y0 = pts[-1]
            x1, y1, x2, y2, x3, y3 = a
            for i in range(1, 15):
                t = i / 14
                s = 1 - t
                pts.append((s**3 * x0 + 3*s*s*t*x1 + 3*s*t*t*x2 + t**3*x3,
                            s**3 * y0 + 3*s*s*t*y1 + 3*s*t*t*y2 + t**3*y3))
    return pts


def fill(target, path, col, stroke=None, width=1):
    pts = shape(path)
    d = ImageDraw.Draw(target)
    d.polygon(pts, fill=col)
    if stroke:
        d.line(pts + pts[:1], fill=stroke, width=width, joint="curve")


def stroke(target, path, col, width=1):
    ImageDraw.Draw(target).line(shape(path), fill=col, width=width, joint="curve")


def cool_grade(art, face=False):
    # Frosted-moon palette: preserve the scarlet hair, purple silk and
    # source linework, suppress hot flats, leave a cool snow bounce below.
    rgba = np.asarray(art).astype(float)
    rgb = rgba[:,:,:3]
    gray = .28 * rgb[:,:,0] + .52 * rgb[:,:,1] + .20 * rgb[:,:,2]
    rgb[:] = rgb * .71 + gray[:,:,None] * .29
    rgb[:] *= np.array([.72, .78, .89])
    # Off-axis cool sky, weak bounce off the snow, and a dark cloth/cheek
    # falloff. Direction matches the moon visible left of the bath roof.
    sky = np.exp(-((X - 422) / 434)**2 - ((Y - 235) / 508)**2)
    snow = np.exp(-((Y - 816) / 262)**2)
    rgb[:] *= (.59 + .40*sky + .14*snow)[:,:,None]
    rgb[:] += (8*snow * (.61 + .39*np.clip((X-150)/850,0,1)))[:,:,None] * np.array([.17,.55,1.0])
    if face:
        # Painted black-red concavity under the brow and down the far jaw,
        # leaving a narrow highlight under the nearer eye and along the nose.
        jaw = np.exp(-((X-739)/122)**2 - ((Y-537)/116)**2)
        temple = np.exp(-((X-795)/122)**2 - ((Y-382)/189)**2)
        catch = np.exp(-((X-551)/94)**2 - ((Y-433)/49)**2)
        rgb[:] *= (1.0 - .32*jaw - .17*temple + .10*catch)[:,:,None]
        rgb[:] += (catch*9.5)[:,:,None]*np.array([.27,.68,1.0])
    grain = np.random.default_rng(333).normal(0, .64, size=SIZE[::-1])
    rgb[:] += grain[:,:,None]
    rgba[rgba[:,:,3] < 4, :3] = 0
    return Image.fromarray(np.clip(rgba, 0, 255).astype("uint8"), "RGBA")


def head(pose):
    dst = Image.new("RGBA", SIZE)
    registered(dst, src("head"))
    eyes = src("eyes")
    if pose:
        # Refit both original eyelash/iris groups around each inner canthus.
        # Lift the lids instead of scaling the entire face.
        eyes = Image.new("RGBA", (1344, 2985))
        base = src("eyes")
        for bounds, lift, extend in [((478, 233, 653, 413), 14, 12), ((653, 230, 846, 413), 13, 10)]:
            x0, y0, x1, y1 = bounds
            clip = base.crop(bounds).resize((x1-x0, y1-y0 + lift + extend), Image.Resampling.BICUBIC)
            eyes.paste(clip,(x0,y0-lift))
    registered(dst, eyes)
    registered(dst, src("brows"), (0, -7 if pose else 0))
    registered(dst, src("nose"))
    if pose == 2:
        # The approved illustration's grin is painted/sculpted, not geometry.
        # Re-register the smile and restore the darker dividing lip.
        grin = src("grin/mouth").crop((578,397,767,487))
        registered(dst, grin.resize((191,92), Image.Resampling.LANCZOS), (564,408))
    else:
        brush = Image.new("RGBA", (1344,2985))
        if pose == 0:
            fill(brush, [("M",620,453),("C",639,455,638,444,652,446),("C",663,449,681,453,693,444),("C",685,457,675,463,657,465),("C",642,465,629,459,620,453)], "#54222b")
            stroke(brush,[("M",620,453),("C",645,456,664,457,693,444)],"#24131e",4)
            stroke(brush,[("M",646,464),("C",656,466,671,464,677,461)],"#ac676a",3)
        else:
            fill(brush,[("M",606,451),("C",625,452,650,452,666,447),("C",682,443,686,441,708,432),("C",697,453,673,476,652,475),("C",630,474,619,460,606,451)],"#24131d")
            fill(brush,[("M",617,455),("C",641,458,662,453,674,448),("C",688,443,691,444,698,439),("C",689,453,666,466,649,467),("C",639,465,629,459,617,455)],"#c4a89e")
            stroke(brush,[("M",631,468),("C",651,480,676,473,690,460)],"#843c4c",5)
        registered(dst, brush)
    registered(dst, src("hair"))
    # The tiny original neck stub follows the head. Fade it where the
    # overlapping fixed collar takes over so the tilt never opens a seam.
    a = np.asarray(dst.getchannel("A")).astype(float)
    a *= np.clip((649-Y)/42, 0, 1)
    dst.putalpha(Image.fromarray(a.astype("uint8")))
    return cool_grade(dst, face=True)


# Brush silhouettes for the lifted bare upper arms / purple-black gloves.
# Both left and right are independent drawings rather than mirrored stamps.
L_ARM = [("M",481,666),("C",444,632,396,620,348,663),("C",327,683,307,714,296,749),("C",282,724,278,676,266,628),("L",190,646),("C",191,706,195,777,235,816),("C",260,845,291,872,330,825),("C",377,766,414,743,458,755),("C",487,743,511,701,481,666)]
L_ARM_SHADE = [("M",212,725),("C",244,768,265,817,292,805),("C",320,794,362,731,385,722),("C",410,706,439,716,465,730),("C",452,754,417,740,388,764),("C",359,785,347,804,330,825),("C",290,870,261,845,235,815),("C",220,801,208,772,204,753)]
R_ARM = [("M",751,660),("C",790,613,830,619,865,651),("C",900,688,917,724,926,750),("C",948,733,961,681,970,648),("L",1051,662),("C",1044,719,1032,789,991,823),("C",949,861,914,868,885,820),("C",859,784,851,747,816,746),("C",770,757,728,702,751,660)]
R_ARM_SHADE = [("M",776,672),("C",818,670,844,707,861,739),("C",881,775,910,831,940,833),("C",969,836,1009,790,1040,741),("C",1016,830,994,831,964,850),("C",918,878,896,843,885,820),("C",861,789,847,749,816,746),("C",802,749,785,742,776,733)]
L_GLOVE = [("M",290,777),("C",261,751,246,738,215,749),("C",202,720,197,687,190,650),("C",184,611,174,573,160,539),("C",145,519,131,504,123,488),("L",99,428),("C",93,413,96,401,105,399),("C",114,395,123,402,128,415),("L",150,461),("C",155,470,162,468,160,455),("L",143,374),("C",139,357,143,348,153,346),("C",164,344,170,351,174,366),("L",195,446),("C",198,455,203,452,203,443),("L",200,342),("C",200,325,205,315,216,314),("C",227,314,234,324,234,340),("L",240,441),("C",240,453,246,455,250,444),("L",267,364),("C",272,346,280,338,291,342),("C",304,347,301,360,298,373),("L",287,465),("C",284,483,284,495,290,504),("C",300,512,317,485,331,479),("C",346,472,354,476,355,486),("C",355,500,343,516,331,535),("C",315,560,289,581,273,589),("C",263,606,263,626,267,649),("C",273,691,286,744,290,777)]
R_GLOVE = [("M",941,780),("C",968,782,996,761,1015,744),("C",1024,712,1032,672,1038,644),("C",1040,621,1054,596,1070,579),("C",1086,558,1091,530,1097,506),("L",1117,450),("C",1122,435,1119,425,1110,424),("C",1098,421,1092,432,1088,444),("L",1065,495),("C",1061,503,1055,500,1057,490),("L",1074,405),("C",1078,392,1074,382,1065,380),("C",1054,377,1049,387,1045,401),("L",1023,478),("C",1020,488,1014,486,1015,476),("L",1019,378),("C",1020,358,1014,350,1003,351),("C",992,351,986,361,985,377),("L",977,470),("C",975,479,970,479,967,469),("L",953,391),("C",950,377,943,368,932,373),("C",921,378,921,389,925,404),("L",934,493),("C",936,512,936,524,930,530),("C",922,538,903,517,888,513),("C",873,508,865,514,870,526),("C",874,540,884,548,902,572),("C",922,598,938,611,952,617),("C",954,642,951,675,945,704),("C",937,735,935,762,941,780)]


def torso():
    dst = Image.new("RGBA", SIZE)
    for outline, shade, col in [(L_ARM,L_ARM_SHADE,"#a96768"),(R_ARM,R_ARM_SHADE,"#c98279")]:
        fill(dst,outline,col,"#211522",8)
        fill(dst,shade,"#754650")
    stroke(dst,[("M",323,750),("C",339,704,363,669,401,649)],"#d89a84",6)
    stroke(dst,[("M",835,646),("C",882,687,896,731,917,757)],"#d29183",7)
    registered(dst, src("torso"))
    return cool_grade(dst)


def palms():
    dst = Image.new("RGBA", SIZE)
    for path,col in [(L_GLOVE,"#413351"),(R_GLOVE,"#4a3b58")]:
        fill(dst,path,col,"#160f20",6)
    for path, col in [
        ([("M",171,544),("C",190,540,203,527,219,532),("C",229,535,236,555,234,574),("C",224,596,220,637,226,659),("L",243,722),("C",224,729,219,737,215,743),("C",195,702,195,631,181,587)],"#2d2239"),
        ([("M",954,556),("C",963,539,974,541,988,552),("C",998,562,998,579,1004,586),("C",1010,596,1029,596,1046,585),("C",1030,618,1032,656,1015,738),("C",1007,745,999,752,991,758),("C",1001,721,988,700,985,667),("C",983,634,970,600,954,556)],"#302540"),
        ([("M",176,499),("C",186,477,207,474,229,479),("C",247,470,270,474,270,493),("C",273,519,251,536,236,540),("C",221,528,212,526,200,531),("C",188,527,181,511,176,499)],"#675776"),
        ([("M",950,523),("C",955,504,970,500,989,504),("C",1012,498,1031,509,1043,523),("C",1044,537,1033,549,1026,553),("C",1005,563,997,553,986,545),("C",973,540,960,544,950,523)],"#726282"),
    ]:
        fill(dst,path,col)
    for path, color, width in [
        ([("M",109,408),("C",117,433,129,460,141,480)],"#897890",5),
        ([("M",150,356),("C",160,384,165,421,175,456)],"#8e7a96",6),
        ([("M",214,329),("C",219,358,220,413,225,451)],"#9c88a0",7),
        ([("M",286,354),("C",280,380,271,419,267,443)],"#8c7599",6),
        ([("M",291,532),("C",307,519,319,497,339,487)],"#8b7596",6),
        ([("M",176,506),("C",189,515,208,504,218,502),("C",239,491,250,500,254,514)],"#302439",5),
        ([("M",203,615),("C",213,660,228,716,248,750)],"#81728d",6),
        ([("M",878,525),("C",900,534,910,555,931,565)],"#897590",6),
        ([("M",934,384),("C",939,413,944,445,952,471)],"#86758f",5),
        ([("M",999,363),("C",997,394,991,439,992,473)],"#a18aa2",7),
        ([("M",1066,394),("C",1059,426,1049,457,1038,490)],"#927f9d",6),
        ([("M",1110,435),("C",1103,454,1092,478,1081,506)],"#8e7798",5),
        ([("M",961,536),("C",970,525,985,518,996,527),("C",1015,539,1024,530,1032,522)],"#362740",5),
        ([("M",1021,637),("C",1019,686,995,737,980,752)],"#847594",6),
    ]:
        stroke(dst,path,color,width)
    return cool_grade(dst)


def prints():
    fog = Image.new("L",SIZE)
    d = ImageDraw.Draw(fog)
    # Smaller warm pressure islands inside the same precise contact pose.
    for box,val in [
        ((101,399,125,429),137),((145,347,171,384),175),((205,315,231,354),190),
        ((275,344,298,378),158),((324,476,351,502),146),((175,470,262,537),147),
        ((196,533,254,563),104),
        ((1087,425,1116,460),153),((1049,382,1074,423),157),((990,350,1017,393),187),
        ((925,372,950,406),153),((871,512,898,542),143),((953,501,1044,562),152),
        ((965,553,1032,586),95)
    ]:
        d.ellipse(box, fill=val)
    shadow = np.asarray(fog.filter(ImageFilter.GaussianBlur(2.7))).astype(float)
    haze = np.asarray(fog.filter(ImageFilter.GaussianBlur(13))).astype(float)
    rng = np.random.default_rng(81)
    grain = rng.uniform(.23, 1, size=SIZE[::-1]) ** 1.8
    # Broken fingerprint arches and thin moisture tracks survive mostly at
    # the edges. Keep the pad itself irregular and translucent.
    ridges = .73 + .27 * np.sin(X*.47 + np.sin(Y*.091)*2.2 + np.sin(X*.062 + Y*.068))
    density = np.clip(shadow * (.23+.69*grain) * ridges + haze * .31,0,210).astype("uint8")
    dst = Image.new("RGBA",SIZE,"#a3b8cb")
    dst.putalpha(Image.fromarray(density))
    return dst


def save(image, name):
    image.resize((900,780),Image.Resampling.LANCZOS).save(OUT/f"{name}.png",optimize=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for i, name in enumerate(("head_stare","head_widen","head_grin")):
        save(head(i),name)
    save(torso(),"shoulders")
    save(palms(),"braced_palms")
    save(prints(),"cold_impressions")
