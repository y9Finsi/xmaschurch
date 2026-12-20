#!/usr/bin/env python3
"""Expand the runtime atlas inventory into per-texture and per-surface dispositions.

Input: JSONL from tools/material_basis_audit.tscn and the upstream summarizer's
CSV directory. 'Active' means bound on a visible node, not seen by the camera.
This is asset triage and structural evidence, not a visual approval shortcut.
"""
import argparse
import csv
import json
import re
from collections import Counter, defaultdict
from pathlib import Path


# The listed originals were not edited in place. Existing independent atlas
# users remain protected, even when a calibrated colour is used on one target.
DISTINCT_COLOR = {
    "Wall_Brick_A_Diffuse_1K.png": "Производная цвета на кладке нефа/заполнении; исходный атлас оставлен у других моделей",
    "Wall_Trim_A_Diffuse_1K.png": "Производная цвета на отделочном камне; UV и исходная парная normal map сохранены",
    "Floor_Brick_A_Diffuse_1K.png": "Производная цвета для восьми модулей пола нефа; UV и парная normal map сохранены",
    "temple_flags.png": "Производная цвета для боковых дорожек, ступеней и алтаря; швы сохранены",
    "slush.png": "Производные цвета/нормалей на открытом грунте; исходная мокрая версия сохранена там, где действительно нужна жижа",
    "slush_n.png": "Рельеф мокрой жижи сохранён на своих оставшихся слоях; для сухого снега другой физический профиль",
    "ceramic.png": "Прежний источник с AI-assisted происхождением снят с используемых поверхностей; не удалён с диска",
    "Plaster001.png": "Оставлена на окрашенных дверях/герметике, с панельной стены снята в пользу пары бетона",
}


def stage_role(row):
    path, roles = row["texture"], row["roles"].lower()
    leaf = path.split("::")[-1].split("/")[-1]
    if "/refboard_pilot/" in path or "/refboard_world/" in path or "/normal_pilot/" in path:
        if re.search(r"_n\.(png|jpg)$", path):
            return ("изменена", "Новая парная карта микрорельефа, линейные данные; не применять к спрайтам")
        return ("изменена", "Новая или адаптированная версия на указанных материалах; исходные UV, масштаб и/или слой учтены")
    if leaf in DISTINCT_COLOR:
        return ("частично заменена", DISTINCT_COLOR[leaf])
    if not row["bound_snapshots"]:
        return ("только зависимость", "Нет активной привязки в просмотренных режимах; не удалялась")
    if path.startswith("[generated"):
        return ("сохранена", "Процедурная маска/градиент генерируется сценой; не перекрашивать как фотоальбедо")
    if path.startswith("res://assets/characters/") or "/textures/characters/" in path or "/dream_1_finale/postcard" in path:
        return ("сохранена", "Авторская/утверждённая иллюстрация, спрайт, тень или маска рига; сохранить силуэт, альфу и UV")
    if "normal" in roles or re.search(r"(normal|_n\.|height|depth|arm|orm|roughness|ao)[_ .]", leaf.lower()):
        return ("сохранена", "Карта данных/рельефа, не цвет; сохранять линейность и геометрию источника")
    if any(x in path.lower() for x in ("glass", "glass_", "stained", "parallax", "horizon_", "lightmap", "snow_particle")):
        return ("сохранена", "Маска, витраж, оптический или дальний слой; не навешивать обычную шероховатость/рельеф автоматически")
    if path.startswith("res://assets/models/") or any(s in path for s in ("/LoafbrrAssets/", "/retroworld/", "/world_rework_art/", "/final_church_assets/")):
        return ("сохранена", "Сохранён авторский/вендорский UV-атлас: не делить, не перетягивать и не унифицировать цвет вслепую")
    return ("сохранена", "Отдельный функциональный слой или существующая локальная фактура; не обнаружена необходимость глобальной замены")


def write_csv(path, names, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as out:
        writer = csv.DictWriter(out, fieldnames=names, delimiter=";")
        writer.writeheader()
        writer.writerows(rows)


def world_path(text):
    # Runtime names assigned by Godot carry counters that change with load order.
    # Normalize only the counter; retain the class and immediate owner path.
    return re.sub(r"@([^@/]+)@\d+", r"@\1", text).replace("/root/MaterialBasisAudit/", "")


def mesh_records(source):
    result = {}
    for p in sorted(source.glob("*.jsonl")):
        records = [json.loads(x) for x in p.read_text().splitlines() if x]
        if not any(x["t"] == "environment" for x in records):
            raise ValueError(f"incomplete snapshot: {p}")
        lookup = {}
        for tag in ("mesh", "mat", "texture"):
            lookup[tag] = {r["id"]: r for r in records if r["t"] == tag}
        for r in records:
            if r["t"] != "instance" or not r["vis"] or not r["count"]:
                continue
            mesh = lookup["mesh"].get(r["mesh"], {})
            path = world_path(r["p"])
            asset = mesh.get("p", "")
            asset = asset if asset.startswith(("res://", "uid://")) else f"[generated {mesh.get('class', 'mesh')}]"
            for layer, mid in enumerate(r["mats"]):
                material = lookup["mat"].get(mid, {})
                basis_set = mesh.get("surfs", [])
                basis = basis_set[layer] if layer < len(basis_set) else {}
                tex_paths = set()
                for semantic, tid in material.get("textures", {}).items():
                    if not tid:
                        continue
                    tex = lookup["texture"].get(tid, {})
                    tex_path = tex.get("p", "")
                    tex_paths.add(f"{semantic}={tex_path}" if tex_path.startswith(("res://", "uid://")) else f"{semantic}=[generated {tex.get('class', '')}]")
                mat_path = material.get("shader") or material.get("p", "")
                if not mat_path.startswith(("res://", "uid://")):
                    mat_path = f"[{material.get('class', 'scene default')}]"
                tex_paths = "; ".join(sorted(tex_paths))
                key = (r["scene"], path, layer, asset, mat_path, tex_paths, basis.get("tri", 0))
                current = result.setdefault(key, {"snapshots": set(), "count": 0, "basis": basis, "name": mesh.get("name", ""), "projection": "трипланар" if material.get("tri") else "по шейдеру" if material.get("shader") else "UV" if basis.get("uv") else "без UV", "normal_input": material.get("normal_writes", material.get("normal", False))})
                current["snapshots"].add(p.stem)
                current["count"] = max(current["count"], r["count"])
    return result


def role_of_plain_surface(text, model, material):
    low = (text + " " + model + " " + material).lower()
    if text.endswith("/Земля"):
        return "сохранено: индекс 1 — борт вычитающего цилиндра шахты Дня 1; его закрывает отдельная каменная облицовка с меньшим радиусом"
    if "поклонный крест и скамьи" in low:
        return "сохранено: пламена шести свечей в наружном киоте; дерево, металл и снег на отдельных материалах"
    if "начальная сцена" in low and "quadmesh" in low:
        return "сохранено: светящаяся щель за дверью холодного старта, не поверхность храма"
    if "/garden/" in low and "cylindermesh" in low:
        return "сохранено: три конуса пламени у поклонного креста; воск и латунное основание отдельно"
    if "/старое кладбище/" in low and "cylindermesh" in low:
        return "сохранено: 18 красных стеклянных стаканов лампад; кромка с литым металлом имеет отдельный материал"
    if "/старое кладбище/" in low and "spheremesh" in low:
        return "сохранено: 18 светящихся фитилей лампад, цвет задаёт пламя"
    if "/residential/courtyard/@meshinstance3d" in low:
        return "сохранено: рассеиватели двух фонарей двора Сна 1; кованый корпус и положение света независимы"
    if "/opentransitionbay/@node3d/@meshinstance3d" in low:
        return "сохранено: светящаяся линза гаражного плафона, корпус отдельно текстурирован"
    if any(x in low for x in ("collision_only", "mat_invisible", "porchbenchhidden")):
        return "сохранено: служебная форма, физика/скрытая постановочная геометрия"
    if any(x in low for x in ("lamp", "lantern", "threshold_light", "crownflames", "garagepracticals", "свет порога", "фонарь")):
        return "сохранено: рассеиватель или источник, материал оптического эффекта"
    if any(x in low for x in ("glass", "windowpane", "transom", "/window ", "::sky", "water", "чай", "mist", "smoke", "/дым", "nighthorizon", "cpuparticles", "loom_dust", "blacktea", "steam")):
        return "сохранено: вода, стекло, частицы или фон; цвет задаёт эффект, а не неровность"
    if any(x in low for x in ("butterpat", "lemon", "teacord", "pencilwriting", "papercrease", "schedulepage", "drainslots")):
        return "сохранено: мелкая геометрическая деталь, шов, чернила или акцент; отдельный тайл не улучшает предмет"
    if "landmarks/" in low:
        return "сохранено: тонкая геометрия мокрого следа поверх связанного снегового материала"
    return "открыто: ручная проверка назначения плоского слоя"


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("project", type=Path)
    cli.add_argument("raw", type=Path)
    cli.add_argument("current", type=Path)
    cli.add_argument("dest", type=Path)
    cli.add_argument("--swatches", type=Path, help="Optional image-contact manifest indexed by texture row ID")
    args = cli.parse_args()
    args.dest.mkdir(parents=True, exist_ok=True)
    with (args.current / "textures.csv").open(encoding="utf-8-sig") as raw:
        texture_rows = list(csv.DictReader(raw, delimiter=";"))
    swatches = json.loads(args.swatches.read_text()) if args.swatches else {}
    for index, row in enumerate(texture_rows, 1):
        path = row["texture"]
        real = args.project / path[6:].split("::")[0] if path.startswith("res://") else None
        status, why = stage_role(row)
        rid = f"T{index:03}"
        row.update({
            "id": rid,
            "contact_sheet": swatches.get(rid) or "",
            "source_check": ("файл найден" if real.is_file() else "ожидался файл/контейнер") if real else "встроенная/процедурная",
            "disposition": status,
            "why": why,
            "visual_scope": "активная привязка в Godot; художественное подтверждение только для представленных ракурсов"
                            if row["visible_snapshots"] else "нет видимости в снятых состояниях",
        })
    keys = ["id", "texture", "dimensions", "contact_sheet", "roles", "disposition", "why", "type", "source_check",
            "visible_snapshots", "bound_snapshots", "dependency_snapshots", "visible_bindings", "bindings", "example_uses", "visual_scope"]
    write_csv(args.dest / "textures.csv", keys, texture_rows)

    rendered = mesh_records(args.raw)
    surfaces = []
    for (scene, path, surf, model, mat, images, tri), info in sorted(rendered.items()):
        outcome = (
            "новый материал или фактура пилота" if any(x in images or x in mat for x in ("refboard_pilot/", "refboard_world/", "normal_pilot/"))
            else "атлас/карты в текущей привязке" if images else
            "процедурная окраска/эффект" if info["projection"] == "по шейдеру" else role_of_plain_surface(path, model, mat)
        )
        surfaces.append({
            "scene": scene, "node": path, "surface": surf, "model": model, "mesh_name": info["name"],
            "material": mat, "texture_slots": images, "mapping": info["projection"],
            "has_normal_usage": info["normal_input"], "triangles_local_mesh": tri,
            "max_population": info["count"], "has_uv": bool(info["basis"].get("uv")),
            "state": ", ".join(sorted(info["snapshots"])), "disposition": outcome,
        })
    write_csv(args.dest / "surfaces.csv", list(surfaces[0]), surfaces)
    summary = {
        "runtime_snapshots": len(list(args.raw.glob("*.jsonl"))),
        "texture_rows": len(texture_rows),
        "active_textures": sum(bool(row["visible_bindings"] and int(row["visible_bindings"])) for row in texture_rows),
        "textures_needing_source_check": sum(row["source_check"] == "ожидался файл/контейнер" for row in texture_rows),
        "dispositions": Counter(row["disposition"] for row in texture_rows),
        "surface_rows": len(surfaces), "surface_dispositions": Counter(row["disposition"] for row in surfaces),
    }
    (args.dest / "inventory_summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
