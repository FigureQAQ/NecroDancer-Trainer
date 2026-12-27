"""Exercise the actual Tk windows without touching player configuration."""
from pathlib import Path
import sys
import tempfile
import time
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import NecroDancerModifier as module


def pump(app):
    for _ in range(8):
        app.update()
        time.sleep(0.03)


def assert_inside(child, parent, label):
    parent.update_idletasks()
    child.update_idletasks()
    right = child.winfo_rootx() + child.winfo_width()
    bottom = child.winfo_rooty() + child.winfo_height()
    parent_right = parent.winfo_rootx() + parent.winfo_width()
    parent_bottom = parent.winfo_rooty() + parent.winfo_height()
    assert child.winfo_rootx() >= parent.winfo_rootx(), f"{label} exceeds left edge"
    assert child.winfo_rooty() >= parent.winfo_rooty(), f"{label} exceeds top edge"
    assert right <= parent_right, f"{label} exceeds right edge"
    assert bottom <= parent_bottom, f"{label} exceeds bottom edge"


def check_inventory(app, installed):
    assert app.controls.winfo_ismapped() and app.item_window_grid.winfo_ismapped()
    assert app.item_window_matches and app._slots
    assert set(app.variables) == set(app.switches)
    assert len(app.value_entries) == 8
    assert list(app.value_entries)[:3] == ["当前生命", "最少生命", "生命上限"]
    if installed:
        seen = []
        while True:
            ids = [key for key, _ in app._slots.values()]
            assert set(ids) == set(app.item_window_photos), "Missing installed icons"
            seen.extend(ids)
            if app.next_page.cget("state") == "disabled":
                break
            app.next_page.invoke()
        assert sorted(seen) == sorted(key for key, _ in app.item_catalog)
        print(f"Verified {len(seen)} icons across all pages")
        grouped = []
        for name, button in app.categories.items():
            if name != "全部":
                button.invoke()
                assert app.item_window_matches, name
                grouped.extend(app.item_window_matches)
        assert sorted(grouped) == sorted(app.item_catalog)
        app.categories["全部"].invoke()
    app.categories["火把"].invoke()
    assert all(key.startswith("torch_") for key, _ in app.item_window_matches)
    app.item_window_search.set("torch_obsidian")
    canvas = app.item_window_grid
    left, top, right, bottom = canvas.bbox("slot0")
    canvas.event_generate("<Button-1>", x=(left+right)//2, y=(top+bottom)//2)
    assert "itemRequest=torch_obsidian\n" in module.MOD_CONFIG.read_text(encoding="utf-8")
    app.item_window_search.set("no-such-item")
    assert not app.item_window_matches and not app._slots
    app.item_window_search.set("")
    app.categories["全部"].invoke()
    app.geometry(f"{app.ui_px(980)}x{app.ui_px(640)}")
    pump(app)
    for key, button in app.categories.items():
        assert button.winfo_height() >= button.winfo_reqheight(), key
    for key, button in app.switches.items():
        assert button.winfo_height() >= button.winfo_reqheight(), key
        assert_inside(button, app.controls, key)
        assert button.winfo_width() >= button.winfo_reqwidth(), key
    for key, entry in app.value_entries.items():
        for child in entry.master.winfo_children():
            assert_inside(child, app.controls, key)
            assert child.winfo_width() >= child.winfo_reqwidth(), key
            assert child.winfo_height() >= child.winfo_reqheight(), key
    app.max_health_value.set("0")
    app.apply_max_health()
    assert "maxHealthValue=0\n" in module.MOD_CONFIG.read_text(encoding="utf-8")


def smoke(dpi, game_dir=None):
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        mod = root / "mods" / "NecroDancerTrainer"
        entities = root / "data" / "entities"
        entities.mkdir(parents=True)
        for name, color in (
            ("player1_armor_body.png", (230, 80, 35, 255)),
            ("player1_heads.png", (245, 210, 80, 255)),
        ):
            module.Image.new("RGBA", (24, 24), color).save(entities / name)
        with patch.multiple(
            module, APPDATA=root, LOCALAPPDATA=root, SAVE_DIR=root / "NecroDancer",
            BACKUP_DIR=root / "backups", MOD_DIR=mod, MOD_CONFIG=mod / "config.txt",
        ), patch.object(module.ProcessFinder, "find", return_value=None), \
                patch.object(module.Trainer, "find_game_dir", return_value=game_dir or root), \
                patch.object(module.Trainer, "get_window_dpi", return_value=dpi):
            app = module.Trainer()
            errors = []
            app.report_callback_exception = lambda *error: errors.append(error)
            try:
                pump(app)
                check_inventory(app, game_dir is not None)
                app.map_button.invoke()
                pump(app)
                positions=[]
                for kind in ("boss","enemy","wall"):
                    app.world_page.change(kind)
                    pump(app)
                    assert app.world_page.submit.winfo_viewable()
                    assert_inside(app.world_page.submit, app.world_page, kind)
                    positions.append(app.world_page.submit.winfo_rooty())
                    assert app.world_page.selected
                    assert bool(app.world_page.position_pad.winfo_viewable()) == (kind != "boss")
                    assert bool(app.world_page.distance_scale.winfo_viewable()) == (kind != "boss")
                    if kind == "boss":
                        assert "传送" in app.world_page.submit.cget("text")
                        if game_dir is not None:
                            assert app.world_page.icon("GoldenLute", 60) is not None
                            assert app.world_page.icon("GoldenLute", 90) is not None
                        with patch.object(app, "request_world") as send:
                            app.world_page.submit.invoke()
                            send.assert_called_once_with("boss", "NextBoss", 0, 0, 1)
                        app.world_page.select("GoldenLute")
                        app.world_page.turn(-1)
                        app.world_page.turn(1)
                        assert app.world_page.selected == "GoldenLute"
                        assert app.world_page.icon("NextBoss", 78)
                assert len(set(positions)) == 1, positions
                app.close_world_page()
                pump(app)
                bomb_switch = app.switches["infinite_bombs"]
                assert bomb_switch.winfo_viewable()
                assert "可消耗道具无限" in bomb_switch.cget("text")
                for value in (1, 0):
                    bomb_switch.invoke()
                    assert f"infiniteBombs={value}\n" in module.MOD_CONFIG.read_text(encoding="utf-8")
                assert app.switches["unlock_all"].winfo_viewable()
                assert "indicate_exit" in app.switches, "Exit-direction switch is missing"
                app.toggle_feature("indicate_exit")
                assert "indicateExit=1\n" in module.MOD_CONFIG.read_text(encoding="utf-8")
                app.toggle_feature("indicate_exit")
                assert "indicateExit=0\n" in module.MOD_CONFIG.read_text(encoding="utf-8")
                app.open_item_window()
                pump(app)
                assert not app.controls.winfo_ismapped()
                assert app.inventory.winfo_width() == app.main.winfo_width()
                assert app.item_window_matches, "Item grid is empty"
                assert app.item_window_grid.winfo_height() > 1, "Item grid has no height"
                app.open_item_window()
                pump(app)
                app.item_window_search.set("\u9ed1")
                app.item_window_search_entry.event_generate("<KeyRelease>", keysym="a")
                pump(app)
                assert any(item == "torch_obsidian" for item, _ in app.item_window_matches)
                app.show_item_tooltip("torch_obsidian", 100, 100)
                pump(app)
                assert app.item_tooltip and app.item_tooltip.winfo_exists()
                assert "直接召唤" in app.item_tooltip_text("familiar_rat")
                app.item_window_search_entry.focus_force()
                app.item_window_search_entry.event_generate("<Escape>")
                pump(app)
                assert app.item_window is None, "Escape did not close the item window"
                assert app.winfo_exists(), "Closing item window also closed the trainer"
                assert app.controls.winfo_ismapped()
                assert app.item_window_search.get() == "黑"
                app.open_item_window()
                pump(app)
                app.close_item_window()
                app.character_skin_catalog["Cadence"] = {
                    "skins": [{
                        "id": "cadence_default", "name": "原始外观", "default": True,
                        "sprites": {
                            "body": {
                                "texture": "ext/entities/player1_armor_body.png",
                                "x": 0, "y": 0, "width": 24, "height": 24,
                                "offsetX": 0, "offsetY": 0,
                            },
                            "head": {
                                "texture": "ext/entities/player1_heads.png",
                                "x": 0, "y": 0, "width": 24, "height": 24,
                                "offsetX": 0, "offsetY": 0,
                            },
                        },
                    }],
                    "selected": "cadence_default", "done": True,
                }
                app.open_character_window()
                pump(app)
                assert len(app.character_window_matches) == 20
                assert len(app.character_window_buttons) == 20
                assert not app.inventory.winfo_ismapped()
                if game_dir:
                    assert all(app.character_window_photos.values())
                for key, button in app.character_window_buttons.items():
                    assert_inside(button, app.character_window_grid, key)
                assert "Cadence" in app.character_window_photos, "Native character art was not loaded"
                assert app.character_window_skin_panel.winfo_exists(), "Skin panel was not created"
                assert app.character_window_skin_preview.cget("image"), "Character preview was not loaded"
                assert "cadence_default" in app.character_window_skin_buttons, "Skin grid is empty"
                app.character_window_skin_buttons["cadence_default"].invoke()
                pump(app)
                assert "characterSkinRequest=cadence_default\n" in module.MOD_CONFIG.read_text(encoding="utf-8")
                app.character_window_search.set("诗人")
                app.character_window_search_entry.event_generate("<KeyRelease>", keysym="a")
                pump(app)
                assert ("Bard", "吟游诗人") in app.character_window_matches
                app.character_window_buttons["Bard"].invoke()
                pump(app)
                config = module.MOD_CONFIG.read_text(encoding="utf-8")
                assert "characterRequest=Bard\n" in config
                assert "characterRequestId=1\n" in config
                assert "characterSkinCatalogRequest=Bard\n" in config
                assert "characterSkinCatalogRequestId=1\n" in config
                app.open_character_window()
                app.character_window_search_entry.focus_force()
                app.character_window_search_entry.event_generate("<Escape>")
                pump(app)
                assert app.character_window is None, "Escape did not close the character window"
                assert app.inventory.winfo_ismapped() and app.controls.winfo_ismapped()
                assert not errors, errors
                print(f"UI smoke passed at {dpi} DPI ({len(app.item_catalog)} catalog items)")
            finally:
                app.close()


if __name__ == "__main__":
    smoke(96)
    smoke(144)
    local = Path(__file__).resolve().parents[2]
    smoke(168, local if (local / "data/necrodancer.xml").is_file() else None)
