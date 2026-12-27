"""Tk interface for the local trainer. Artwork is drawn at run time."""
from __future__ import annotations

import ctypes
import ctypes.wintypes
import math
import random
import tkinter as tk
import xml.etree.ElementTree as ET
from tkinter import ttk

from PIL import Image, ImageDraw, ImageTk
from world_catalog import GROUPS, WALLS, WALL_IMAGES

BG = "#181419"
DARK = "#100e12"
PANEL = "#201a1b"
RAISED = "#352822"
EDGE = "#634934"
GOLD = "#f4c371"
PALE = "#ffe5ac"
TEXT = "#f4e4cb"
MUTED = "#bb9f83"
AQUA = "#76dfc0"

CHARACTER_SKILLS = {
    "Cadence": ("标准节奏", "以匕首和铲子开局。每拍移动、攻击或挖墙，捡到新武器后按它的攻击范围走位。"),
    "Melody": ("金鲁特琴", "每次移动后用琴声攻击周围的敌人。绕到敌人身旁就能出手，记得留一格落脚点。"),
    "Aria": ("匕首与完美节拍", "只能使用匕首。受伤或错过节拍都会致命，遇到空拍也要安排好动作。"),
    "Dorian": ("诅咒跳跃靴", "穿着无法脱下的跳跃靴，能跨越多个格子。步幅太短会受伤，起跳前先看落点。"),
    "Eli": ("踢炸弹", "普通踢击只击退，不造成伤害。放下炸弹后朝它移动，将炸弹踢向敌人。关闭「可消耗道具无限」会将无限炸弹改为 1 枚。"),
    "Monk": ("守贫之誓", "触碰金币会致命。每家商店可以免费拿一件道具，击杀敌人后要绕开掉落的金币。"),
    "Dove": ("和平通关", "无法用攻击伤害敌人，但出口无需击败守关怪就能通过。利用地形避开追兵。"),
    "Coda": ("三重挑战", "双倍节奏，只能用匕首。丢拍、受伤或碰到金币都会致命。"),
    "Bolt": ("双倍节奏", "行动节拍加倍。提前规划连续几步的移动和攻击，避免在转角来不及变向。"),
    "Bard": ("自由节奏", "不用跟随音乐行动。你每走一步，敌人才跟着行动一次，可停下来观察走位。"),
    "Diamond": ("八向移动", "同时按下两个相邻方向键即可斜走。利用对角线绕开正面的攻击路线。"),
    "Nocturna": ("蝙蝠变身", "可以在人形和蝙蝠形态间切换。人形使用装备，蝙蝠形态可依靠攻击吸血。"),
    "Tempo": ("击杀续命", "能一击击杀敌人，但有生存倒计时。连续击杀可补充时间，别在空房间逗留。"),
    "Reaper": ("收割灵魂", "击杀敌人后收割灵魂，灵魂会跟随你行动并伤害碰到的敌人。"),
    "Chaunter": ("灵魂附身", "可以附身于击败的敌人，利用宿主的能力作战。换宿主前先观察附近的威胁。"),
    "Klarinetta": ("旋转巨剑", "巨剑占据身旁一格。用组合按键挥动巨剑，让剑刃扫过敌人所在的格子。"),
    "Suzu": ("击杀冲锋", "击败敌人后会沿攻击方向高速冲锋。出手前先看清这条路上的敌人和落点。"),
    "Mary": ("保护小羊", "小羊会跟着你移动。小羊死亡也会让你丧命，转弯时别把它留在敌人面前。"),
    "Coldsteel_Coldsteel": ("大葱与歌吟", "可以斜向移动，用大葱穿过敌阵发动攻击。施放歌吟术可以魅惑敌人并挖开墙壁。"),
    "Goldman_Goldman": ("铲击弹跳", "可以斜向移动，借敌人和墙壁连续弹跳。还能向下挖掘，寻找通往下一层的捷径。"),
}

CATEGORIES = (
    ("全部", "addchest_red"), ("武器", "weapon_longsword"), ("头部装备", "head_helm"),
    ("护甲", "armor_chainmail"), ("鞋子", "feet_boots_speed"), ("铲子", "shovel_titanium"),
    ("火把", "torch_3"), ("饰品", "ring_gold"), ("法术", "spell_fireball"),
    ("食物", "food_1"), ("使魔", "familiar_rat"), ("资源", "resource_diamond"),
    ("道具", "misc_potion"),
)

SWITCHES = (
    ("invincible", "无敌"), ("one_hit", "一击必杀"), ("double_damage", "双倍伤害"),
    ("force_beat", "强制跟拍"), ("indicate_exit", "指示出口"), ("dig_all", "挖掘全部"),
    ("free_shop", "商店免费"), ("keep_coins_on_transition", "跨区留金"), ("infinite_bombs", "可消耗道具无限"),
)


def heart():
    art = (
        "..kkk...kkk..",
        ".kpppkkkrrrk.",
        "kpwwpprrrrrek",
        "kpwprrrrrrrek",
        "kprrrrrrrreek",
        "krrrrrrrreeek",
        ".krrrrrreeek.",
        "..krrrreeek..",
        "...krreeek...",
        "....keeek....",
        ".....kek.....",
        "......k......",
    )
    palette = dict(k="#210e19", p="#ff8673", w="#fff2ca", r="#f14449", e="#ab1e42")
    im = Image.new("RGBA", (13, 12))
    for y, row in enumerate(art):
        for x, pixel in enumerate(row):
            if pixel in palette:
                im.putpixel((x, y), (*bytes.fromhex(palette[pixel][1:]), 255))
    return im


def skyline(width, height):
    """A small pixel panorama, fading to solid color under the toolbar."""
    im = Image.new("RGB", (560, 40), BG)
    d = ImageDraw.Draw(im)
    rng = random.Random(16)
    for y in range(40):
        d.line((0, y, 559, y), (42 + 4*y, 24 + 2*y, 47 + y))
    for _ in range(85):
        x, y = rng.randrange(560), rng.randrange(26)
        d.point((x, y), rng.choice(["#ae7b74", "#f7c788", "#855765"]))
    for r, color in [(18, "#8d4950"), (15, "#ba5d4c"), (12, "#ffbd6f"), (11, "#ffe8a5")]:
        d.ellipse((283-r, 20-r, 283+r, 20+r), fill=color)
    for _ in range(18):
        x, y = rng.randint(175, 335), rng.randint(14, 30)
        d.line((x, y, x+rng.randint(6, 24), y), "#bf6552")
    for layer, color in enumerate(["#743d49", "#482436", "#2b1926"]):
        x, y = 0, 20
        while x < 560:
            step = rng.randint(9, 25)
            top = rng.randint(11, 25) + layer*6
            d.polygon([(x, 40), (x, y), (x+step, top), (x+step, 40)], fill=color)
            x, y = x+step, top
    ink = "#1b131d"
    d.rectangle((242, 22, 268, 39), ink)
    for x, y, r in [(230, 26, 3), (241, 18, 3), (250, 14, 5), (259, 21, 3), (266, 16, 3), (273, 26, 2)]:
        d.rectangle((x-r, y, x+r, 39), ink)
        d.polygon([(x-r-1, y), (x, y-2*r-2), (x+r+1, y)], ink)
        d.line((x, y-2*r-4, x, y), ink)
        for a in range(x-r+1, x+r, 3):
            for b in range(y+2, 33, 5):
                if rng.random() > .35:
                    d.line((a, b, a, b+1), "#f5a453")
    for x, y in [(298, 11), (306, 8), (310, 15), (238, 8)]:
        d.line([(x-2, y), (x, y+1), (x+2, y)], ink)
    for x in range(0, 560, 3):
        h = rng.randint(4, 15) if x < 212 or x > 306 else rng.randint(1, 5)
        d.polygon([(x-4, 40), (x, 40-h), (x+4, 40)], ink)
    alpha = Image.new("L", im.size)
    mask = ImageDraw.Draw(alpha)
    for x in range(560):
        value = max(0, min(1, (x-108)/110, (384-x)/84))
        mask.line((x, 0, x, 39), round(value*255))
    im = Image.composite(im, Image.new("RGB", im.size, BG), alpha)
    return im.resize((width, height), Image.Resampling.NEAREST)


def parchment(size):
    """Bevel and gently mottled ground for a single inventory slot."""
    rng = random.Random(27)
    tile = Image.new("RGB", (48, 48))
    for y in range(48):
        for x in range(48):
            shade = round(56 * (((x-23.5)**2+(y-23.5)**2)/1104)**.92) + rng.randint(-4, 4)
            tile.putpixel((x, y), (min(255, 255-shade), 235-shade, 194-shade))
    d = ImageDraw.Draw(tile)
    for n, color in enumerate(("#0d0909", "#744a31", "#ca9861", "#af7949")):
        d.rectangle((n, n, 47-n, 47-n), outline=color)
    d.line([(2, 44), (2, 2), (45, 2)], "#f2cc8c")
    for x in (4, 43):
        for y in (4, 43):
            d.point((x, y), "#885530")
    return tile.resize((size, size), Image.Resampling.NEAREST)


class TrainerUI:
    def font(self, size=14, bold=False, face=None):
        return (face or self.font_family, -self.ui_px(size), "bold" if bold else "normal")

    def button(self, parent, text, command, *, primary=False, size=14, **kwargs):
        normal, fg = ("#e7ae58", "#221611") if primary else (RAISED, PALE)
        hover = "#ffcf79" if primary else "#513a28"
        button = tk.Button(
            parent, text=text, command=command, fg=fg, bg=normal, relief="flat",
            activeforeground=fg, activebackground=hover, bd=0, highlightthickness=0,
            cursor="hand2", font=self.font(size, True), padx=0, pady=0, **kwargs,
        )
        button.bind("<Enter>", lambda _: button.configure(bg=hover))
        button.bind("<Leave>", lambda _: button.configure(bg=normal))
        return button

    def build_ui(self):
        sw, sh = self.winfo_screenwidth(), self.winfo_screenheight()
        area = ctypes.wintypes.RECT()
        if self.user32.SystemParametersInfoW(48, 0, ctypes.byref(area), 0):
            sw, sh = area.right-area.left, area.bottom-area.top
        usable_h = sh - self.ui_px(44)
        self.scale_factor = min(self.scale_factor, (sw-24)/980, usable_h/640)
        p = self.ui_px
        self.font_family = "Microsoft YaHei UI"
        self.title("节奏地牢修改器   •   NecroDancer Trainer")
        self.configure(bg=BG)
        self.minsize(p(980), p(640))
        self.geometry(f"{min(sw-24, p(1180))}x{min(usable_h, p(764))}")
        self.update_idletasks()
        try:
            dark = ctypes.c_int(1)
            ctypes.windll.dwmapi.DwmSetWindowAttribute(
                self.native_window_handle(), 20, ctypes.byref(dark), ctypes.sizeof(dark))
        except (AttributeError, OSError):
            pass
        self._heart = ImageTk.PhotoImage(heart().resize((p(39), p(36)), Image.Resampling.NEAREST))
        self.iconphoto(True, self._heart)
        self._build_banner()
        tk.Frame(self, bg="#9e7341", height=p(1)).pack(fill="x")
        foot = tk.Frame(self, bg=DARK, height=p(36))
        foot.pack(side="bottom", fill="x")
        foot.pack_propagate(False)
        tk.Frame(foot, bg=EDGE, height=p(1)).pack(fill="x")
        tk.Label(foot, bg=DARK, fg=GOLD, text="◆", font=self.font(13)).pack(side="left", padx=(p(20),p(8)))
        tk.Label(foot, bg=DARK, fg=MUTED, textvariable=self.status, font=self.font(13),
                 anchor="w").pack(side="left", fill="x", expand=True, padx=(0, p(12)))
        self.status.set("悬停查看道具说明，点击图标获取道具。")
        self.main = tk.Frame(self, bg=BG)
        self.main.pack(fill="both", expand=True, padx=p(18), pady=(p(10), p(12)))
        self.main.grid_propagate(False)
        self.main.grid_rowconfigure(0, weight=1)
        self.main.grid_columnconfigure(0, weight=7, uniform="split")
        self.main.grid_columnconfigure(1, weight=5, uniform="split")
        self._build_inventory()
        self.world_page = None
        self._build_controls()
        self.bind("<Escape>", self._escape)
        self.bind("<Control-f>", self._focus_search)
        self.bind("<Prior>", lambda _: self._turn_page(-1))
        self.bind("<Next>", lambda _: self._turn_page(1))

    def _build_banner(self):
        p = self.ui_px
        banner = tk.Canvas(self, height=p(76), bg=BG, highlightthickness=0, bd=0)
        banner.pack(fill="x")
        backdrop = banner.create_image(0, 0, anchor="nw")
        def resize(event):
            self._scenery = ImageTk.PhotoImage(skyline(event.width, event.height))
            banner.itemconfigure(backdrop, image=self._scenery)
        banner.bind("<Configure>", resize)
        banner.create_image(p(40), p(38), image=self._heart)
        banner.create_text(p(72), p(27), text="节奏地牢修改器", fill=PALE,
                           font=self.font(23, True), anchor="w")
        banner.create_text(p(73), p(53), text="NECRODANCER  TRAINER", fill="#cf995e",
                           font=self.font(13, True, "Consolas"), anchor="w")
        actions = tk.Frame(banner, bg=BG)
        actions.place(relx=1, rely=.5, anchor="e", x=-p(18), height=p(35))
        for title, command, width, primary in (
                ("启动游戏", self.launch_game, 94, True), ("重新连接", self.attach, 88, False)):
            self.button(actions, title, command, primary=primary).pack(
                side="right", fill="y", ipadx=p((width-56)//2), padx=(p(8), 0))
        process = tk.Label(actions, textvariable=self.process_text, font=self.font(13, True),
                           bg=BG, fg=MUTED)
        process.pack(side="right", padx=(p(6), p(8)))
        dot = tk.Label(actions, text="●", font=self.font(11), bg=BG)
        dot.pack(side="right")
        def indicate(*_):
            state = self.process_text.get()
            color = MUTED if state == "游戏未运行" else AQUA if "Mod 已加载" in state else GOLD
            dot.configure(fg=color)
            process.configure(fg=color)
        self.process_text.trace_add("write", indicate)
        indicate()

    def _escape(self, _event):
        if self.world_page:
            self.close_world_page()
        elif self.character_window:
            self.close_character_window()
        elif self.item_window:
            self.close_item_window()
        elif self.item_window_search.get():
            self.item_window_search.set("")
        else:
            self.close()
        return "break"

    def _focus_search(self, _event=None):
        entry = self.character_window_search_entry if self.character_window else self.item_window_search_entry
        if self.world_page:
            entry = self.world_page.search_entry
        entry.focus_set()
        entry.selection_range(0, "end")
        return "break"

    def _search(self, parent, variable, placeholder):
        p = self.ui_px
        box = tk.Frame(parent, bg=DARK, highlightbackground=EDGE, highlightthickness=p(1))
        box.pack(side="left", fill="both", expand=True, padx=p(12))
        lens = tk.Canvas(box, bg=DARK, bd=0, highlightthickness=0, width=p(25), height=p(24))
        lens.pack(side="left", padx=(p(5), 0))
        lens.create_oval(p(4), p(4), p(15), p(15), width=p(2), outline=MUTED)
        lens.create_line(p(14), p(14), p(20), p(20), width=p(2), fill=MUTED)
        entry = tk.Entry(box, textvariable=variable, bg=DARK, fg=TEXT, bd=0, relief="flat",
                         font=self.font(), insertbackground=GOLD, width=1)
        clear = tk.Label(box, bg=DARK, fg=MUTED, text="×", cursor="hand2", font=self.font(19))
        clear.pack(side="right", padx=p(6))
        entry.pack(side="left", fill="x", expand=True)
        hint = tk.Label(entry, bg=DARK, text=placeholder, fg=MUTED, font=self.font(13))
        hint.bind("<Button-1>", lambda _: entry.focus_set())
        clear.bind("<Button-1>", lambda _: (variable.set(""), entry.focus_set()))
        def sync(*_):
            focused = self.focus_get() == entry
            box.configure(highlightbackground=GOLD if focused else EDGE)
            clear.configure(fg=MUTED if variable.get() else DARK)
            if variable.get() or focused:
                hint.place_forget()
            else:
                hint.place(x=0, rely=.5, anchor="w")
        variable.trace_add("write", sync)
        entry.bind("<FocusIn>", sync)
        entry.bind("<FocusOut>", sync)
        sync()
        return entry

    def _build_inventory(self):
        p = self.ui_px
        self.inventory = tk.Frame(self.main, bg=BG)
        self.inventory.grid(row=0, column=0, sticky="nsew", padx=(0, p(18)))
        self.inventory.grid_propagate(False)
        self.inventory.grid_rowconfigure(1, weight=1)
        self.inventory.grid_columnconfigure(1, weight=1)
        bar = tk.Frame(self.inventory, bg=BG, height=p(36))
        bar.grid(row=0, column=0, columnspan=2, sticky="ew", pady=(p(4), p(10)))
        bar.pack_propagate(False)
        tk.Label(bar, text="道具库", font=self.font(19, True), fg=GOLD, bg=BG).pack(side="left")
        self.item_window_search = tk.StringVar()
        self.item_window_search_entry = self._search(bar, self.item_window_search, "搜索中文名或道具 ID")
        self.expand_button = self.button(bar, "展开", self._toggle_inventory, size=13)
        self.expand_button.pack(side="right", fill="y", ipadx=p(12))
        self.button(bar, "角色与皮肤", self.open_character_window, size=13).pack(
            side="right", fill="y", ipadx=p(12), padx=(0, p(7)))

        self.item_window_category = tk.StringVar(value="全部")
        nav = tk.Frame(self.inventory, bg=BG, width=p(96))
        nav.grid(row=1, column=0, sticky="ns", padx=(0, p(10)))
        nav.grid_propagate(False)
        nav.grid_columnconfigure(0, weight=1)
        self.categories = {}
        for row, (name, icon_id) in enumerate(CATEGORIES):
            nav.grid_rowconfigure(row, weight=1, uniform="nav")
            icon = self.item_icon(icon_id, p(21))
            button = tk.Button(nav, text="  " + ("头饰" if name == "头部装备" else name),
                               font=self.font(14, True), cursor="hand2", bg=BG, fg=TEXT,
                               image=icon or "", compound="left", bd=0, relief="flat", pady=0,
                               activebackground=RAISED, activeforeground=GOLD,
                               command=lambda category=name: self.item_window_category.set(category))
            button.image = icon
            button.grid(row=row, column=0, sticky="nsew", pady=p(1))
            button.bind("<Enter>", lambda e: e.widget.configure(fg=GOLD))
            button.bind("<Leave>", lambda _, k=name: self._nav_style(k))
            self.categories[name] = button
        self.item_window_canvas = self.item_window_grid = tk.Canvas(
            self.inventory, bg=BG, bd=0, highlightthickness=0, width=1, height=1)
        grid = self.item_window_grid
        grid.grid(row=1, column=1, sticky="nsew")
        grid.bind("<Configure>", self._queue_slots)
        grid.bind("<Motion>", self._hover_slot)
        grid.bind("<Leave>", self._leave_slot)
        grid.bind("<Button-1>", self._click_slot)
        grid.bind("<MouseWheel>", lambda e: self._turn_page(-1 if e.delta > 0 else 1))
        self._pending_slots = None
        self._slots = {}
        self._hover = None
        self._tooltip_job = None
        self._page_start = 0
        self._capacity = 1
        pager = tk.Frame(self.inventory, bg=BG, height=p(34))
        pager.grid(row=2, column=0, columnspan=2, sticky="ew", pady=(p(9), 0))
        pager.pack_propagate(False)
        self.item_count = tk.Label(pager, bg=BG, fg=MUTED, font=self.font(13))
        self.item_count.pack(side="left", padx=(p(4), p(12)))
        self.next_page = self.button(pager, "▶", lambda: self._turn_page(1))
        self.next_page.pack(side="right", fill="y", ipadx=p(12))
        self.page_label = tk.Label(pager, bg=BG, fg=PALE, font=self.font(16, True, "Consolas"))
        self.page_label.pack(side="right", padx=p(10))
        self.prev_page = self.button(pager, "◀", lambda: self._turn_page(-1))
        self.prev_page.pack(side="right", fill="y", ipadx=p(12))
        self.item_window_status = tk.StringVar()
        tk.Label(pager, textvariable=self.item_window_status, bg=BG, fg=AQUA,
                 anchor="w", font=self.font(14, True)).pack(side="left", fill="x", expand=True)
        self.item_window_search.trace_add("write", self._filter_items)
        self.item_window_category.trace_add("write", self._filter_items)
        self.item_window_search_entry.bind("<Return>", self._first_item)
        self._filter_items()

    def _nav_style(self, name):
        selected = self.item_window_category.get() == name
        self.categories[name].configure(bg="#553921" if selected else BG, fg=GOLD if selected else TEXT)

    def _filter_items(self, *_):
        for name in self.categories:
            self._nav_style(name)
        query = self.item_window_search.get().strip()
        category = self.item_window_category.get()
        matches = self.catalog_matches(query, self.item_catalog)
        self.item_window_matches = [
            (key, name) for key, name in matches if category == "全部"
            or self.item_category(key, self.item_metadata.get(key, {})) == category
        ]
        if not query and category == "全部":
            # Bring a varied set of common equipment to the first page.
            priority = {key: rank for rank, key in enumerate(self.item_aliases)}
            self.item_window_matches.sort(key=lambda pair: priority.get(pair[0], len(priority)))
        self._page_start = 0
        self.item_window_status.set("")
        self.item_count.configure(text=f"共 {len(self.item_window_matches)} 件")
        self._draw_slots()

    def _first_item(self, _event):
        if self.item_window_matches and self.item_window_search.get().strip():
            self.request_item(self.item_window_matches[self._page_start][0])

    def _queue_slots(self, _event):
        if self._pending_slots is not None:
            self.after_cancel(self._pending_slots)
        self._pending_slots = self.after(55, self._draw_slots)

    def _draw_slots(self):
        if self._pending_slots is not None:
            self.after_cancel(self._pending_slots)
            self._pending_slots = None
        canvas = self.item_window_grid
        w, h = canvas.winfo_width(), canvas.winfo_height()
        if min(w, h) < 10:
            return
        self._leave_slot()
        canvas.delete("all")
        self._slots.clear()
        self.item_window_photos.clear()
        p = self.ui_px
        cols, rows = max(1, round(w/p(69))), max(1, round(h/p(69)))
        gap = p(5)
        side = min(w//cols, h//rows) - gap
        self._capacity = cols*rows
        count = len(self.item_window_matches)
        page = self._page_start // self._capacity
        self._page_start = page * self._capacity
        pages = max(1, math.ceil(count/self._capacity))
        self.page_label.configure(text=f"{page+1} / {pages}")
        self.prev_page.configure(state="disabled" if page == 0 else "normal")
        self.next_page.configure(state="disabled" if page+1 >= pages else "normal")
        if not count:
            canvas.create_text(w//2, h//2, text="没有匹配的道具", fill=MUTED, font=self.font(16))
            return
        self._tile = ImageTk.PhotoImage(parchment(side))
        for index, (key, name) in enumerate(self.item_window_matches[self._page_start:self._page_start+self._capacity]):
            row, col = divmod(index, cols)
            x = round((col+.5)*w/cols)
            y = round((row+.5)*h/rows)
            tag = f"slot{index}"
            canvas.create_image(x, y, image=self._tile, tags=tag)
            icon = self.item_icon(key, min(p(50), side-p(6)))
            if icon:
                self.item_window_photos[key] = icon
                canvas.create_image(x, y, image=icon, tags=tag)
            else:
                canvas.create_text(x, y, width=side-p(6), fill="#45261e", font=self.font(12, True),
                                   justify="center", text=self.item_name_in_chinese(key, name)[:8], tags=tag)
            self._slots[tag] = (key, name)
        self._outline = canvas.create_rectangle(0, 0, 1, 1, outline="#ffda68",
                                                width=p(2), state="hidden")

    def _turn_page(self, delta):
        if self.world_page:
            self.world_page.turn(delta)
            return
        if self.character_window:
            return
        target = self._page_start + delta*self._capacity
        if 0 <= target < len(self.item_window_matches):
            self._page_start = target
            self._draw_slots()

    def _slot_at(self, event):
        for item in reversed(self.item_window_grid.find_overlapping(event.x, event.y, event.x, event.y)):
            for tag in self.item_window_grid.gettags(item):
                if tag in self._slots:
                    return tag
        return None

    def _click_slot(self, event):
        tag = self._slot_at(event)
        if tag:
            self._leave_slot()
            self.request_item(self._slots[tag][0])

    def _leave_slot(self, _event=None):
        if self._tooltip_job is not None:
            self.after_cancel(self._tooltip_job)
            self._tooltip_job = None
        self.hide_item_tooltip()
        if self._hover:
            self.item_window_grid.itemconfigure(self._outline, state="hidden")
            self.item_window_grid.configure(cursor="")
            self._hover = None
            self.item_window_status.set("")

    def _hover_slot(self, event):
        tag = self._slot_at(event)
        if self._hover == tag:
            return
        self._leave_slot()
        if not tag:
            return
        self._hover = tag
        canvas = self.item_window_grid
        canvas.configure(cursor="hand2")
        canvas.coords(self._outline, *canvas.bbox(tag))
        canvas.itemconfigure(self._outline, state="normal")
        key, name = self._slots[tag]
        self.item_window_status.set(self.item_name_in_chinese(key, name))
        def tooltip():
            self._tooltip_job = None
            self.show_item_tooltip(key, *canvas.winfo_pointerxy())
        self._tooltip_job = self.after(320, tooltip)

    def _toggle_inventory(self):
        if self.item_window:
            self.close_item_window()
        else:
            self.open_item_window()

    def open_item_window(self):
        """Expand the inventory in place, keeping its current filters."""
        if self.item_window and self.item_window.winfo_exists():
            self.item_window_search_entry.focus_set()
            return
        if self.character_window:
            self.close_character_window()
        self.item_window = self.inventory
        self.controls.grid_remove()
        self.inventory.grid_configure(columnspan=2, padx=0)
        self.expand_button.configure(text="收起")
        self.item_window_search_entry.focus_set()

    def close_item_window(self):
        self._leave_slot()
        self.item_window = None
        self.inventory.grid_configure(columnspan=1, padx=(0, self.ui_px(18)))
        self.controls.grid()
        self.expand_button.configure(text="展开")
        self.focus_set()

    def _heading(self, parent, row, text, note=""):
        p = self.ui_px
        strip = tk.Frame(parent, bg=PANEL)
        strip.grid(row=row, column=0, sticky="ew")
        tk.Label(strip, text="◆", bg=PANEL, fg="#d59548", font=self.font(12)).pack(side="left")
        tk.Label(strip, text=text, bg=PANEL, fg=GOLD, pady=0, font=self.font(16, True)).pack(
            side="left", padx=(p(5), p(10)))
        if note:
            tk.Label(strip, text=note, bg=PANEL, fg=MUTED, font=self.font(12)).pack(
                side="right", padx=(p(10), 0))
        tk.Frame(strip, height=p(1), bg=EDGE).pack(side="left", fill="x", expand=True)
        return strip

    def _build_controls(self):
        p = self.ui_px
        self.controls = panel = tk.Frame(self.main, bg=PANEL, padx=p(16), pady=p(7),
                                         highlightbackground=EDGE, highlightthickness=p(1))
        panel.grid(row=0, column=1, sticky="nsew")
        panel.grid_propagate(False)
        panel.grid_columnconfigure(0, weight=1)
        for row, weight in enumerate((34, 111, 37, 40, 40, 40, 40, 40, 40, 40, 49, 36, 36, 40)):
            panel.grid_rowconfigure(row, weight=weight, uniform="controls")
        self._heading(panel, 0, "玩法开关", "点击即生效")
        flags = tk.Frame(panel, bg=PANEL)
        flags.grid(row=1, column=0, sticky="nsew")
        for i in range(3):
            flags.grid_columnconfigure(i, weight=(29, 30, 41)[i], uniform="flags")
            flags.grid_rowconfigure(i, weight=1, uniform="flags")
        for index, (key, label) in enumerate(SWITCHES):
            button = self._switch(flags, key, label)
            button.grid(row=index//3, column=index%3, sticky="nsew", padx=p(1), pady=p(1))
        self._heading(panel, 2, "数值设置", "回车应用")
        self.value_entries = {}
        for index, (icon, label, variable, command, low, high) in enumerate((
            ("misc_heart_container", "当前生命", self.current_health_value, self.apply_current_health, 1, 999),
            ("misc_heart_container_cursed", "最少生命", self.min_health_value, self.apply_min_health, 0, 999),
            ("misc_heart_container_empty", "生命上限", self.max_health_value, self.apply_max_health, 0, 999),
            ("resource_coin10", "金币数量", self.coins_value, self.apply_coins, 0, 2147483647),
            ("coins_x2", "击杀金币倍率", self.coins_multiplier_value, self.apply_coins_multiplier, 1, 100),
            ("torch_3", "视野（格）", self.vision_radius_value, self.apply_vision_radius, 0, 20),
            ("misc_map", "目标关卡", self.level_value, self.apply_level, 1, 99),
        )):
            self._value_row(index+3, icon, label, variable, command, low, high,
                            "跳转" if variable is self.level_value else "应用")
        quick = tk.Frame(panel, bg=PANEL)
        quick.grid(row=10, column=0, sticky="nsew", pady=p(5))
        for i in range(3):
            quick.grid_columnconfigure(i, weight=1, uniform="quick")
        quick.grid_rowconfigure(0, weight=1)
        self.button(quick, "显示本层道具", self.show_all_items, size=13).grid(
            row=0, column=0, sticky="nsew", padx=(0, p(4)))
        self._switch(quick, "global_vision", "全局视野").grid(row=0, column=1, sticky="nsew")
        self.map_button = self.button(quick, "召唤与造墙", self.open_world_page, size=13, primary=True)
        self.map_button.grid(row=0, column=2, sticky="nsew", padx=(p(4), 0))
        save_header = self._heading(panel, 11, "本地存档", "退出游戏后写入")
        self._switch(save_header, "unlock_all", "区域角色解锁").pack(side="right", padx=p(5))
        account = tk.Frame(panel, bg=PANEL)
        account.grid(row=12, column=0, sticky="nsew", pady=p(1))
        tk.Label(account, text="存档账号", pady=0, fg=TEXT, bg=PANEL, font=self.font(14)).pack(
            side="left", padx=(p(4),p(14)))
        style = ttk.Style(self)
        style.theme_use("clam")
        style.configure("Archive.TCombobox", foreground=TEXT, fieldbackground=DARK,
                        arrowcolor=GOLD, background=RAISED, bordercolor=EDGE,
                        lightcolor=EDGE, darkcolor=EDGE, arrowsize=p(16))
        style.map("Archive.TCombobox", fieldbackground=[("readonly", DARK)],
                  selectbackground=[("readonly", DARK)], selectforeground=[("readonly", TEXT)],
                  foreground=[("readonly", TEXT)])
        self.save_account_combo = ttk.Combobox(
            account, textvariable=self.save_account, state="readonly", style="Archive.TCombobox",
            font=self.font(13), width=1, postcommand=self.refresh_save_accounts)
        self.save_account_combo.pack(side="left", fill="both", expand=True)
        self.save_account_combo.bind("<<ComboboxSelected>>", self.refresh_diamonds)
        self._value_row(13, "resource_diamond", "永久钻石", self.diamond_value,
                        self.write_diamonds, 0, 2147483647, "写入")

    def _switch(self, parent, key, label):
        button = tk.Button(parent, command=lambda k=key: self.toggle_feature(k),
                           cursor="hand2", anchor="w", text="  "+label, font=self.font(13, True),
                           relief="flat", bd=0, compound="left", padx=self.ui_px(4), pady=0,
                           activebackground=RAISED, activeforeground=GOLD)
        self.switches[key] = button
        self.update_switch(key)
        button.bind("<Enter>", lambda e: e.widget.configure(bg="#493426"))
        button.bind("<Leave>", lambda _, k=key: self.update_switch(k))
        return button

    def update_switch(self, key):
        button = self.switches.get(key)
        if button is None:
            return
        active = self.variables[key].get()
        mark = Image.new("RGBA", (18, 18))
        draw = ImageDraw.Draw(mark)
        draw.rectangle((1, 1, 16, 16), fill=GOLD if active else DARK, outline=GOLD if active else "#866a50")
        if active:
            draw.line([(4, 8), (8, 12), (14, 5)], fill="#352416", width=3)
        size = self.ui_px(17)
        button.image = ImageTk.PhotoImage(mark.resize((size, size), Image.Resampling.NEAREST))
        button.configure(image=button.image, bg="#4b3422" if active else "#2b2221",
                         fg=GOLD if active else TEXT)

    def _value_row(self, row, icon, label, variable, command, low, high, action):
        p = self.ui_px
        box = tk.Frame(self.controls, bg=PANEL)
        box.grid(row=row, column=0, sticky="nsew", pady=p(1))
        picture = self.item_icon(icon, p(22))
        caption = tk.Label(box, text="  "+label, fg=TEXT, bg=PANEL, font=self.font(14),
                           image=picture or "", compound="left", pady=0)
        caption.image = picture
        box.grid_columnconfigure(0, weight=1)
        box.grid_rowconfigure(0, weight=1)
        for column, size in ((1, 30), (2, 98), (3, 30), (4, 65)):
            box.grid_columnconfigure(column, minsize=p(size))
        caption.grid(row=0, column=0, sticky="w")
        self.button(box, action, command, size=13).grid(
            row=0, column=4, sticky="nsew", padx=(p(9), 0))

        def step(delta):
            try:
                value = float(variable.get()) if variable is self.coins_multiplier_value else int(variable.get())
            except ValueError:
                value = 0
            result = max(low, min(high, value+delta))
            variable.set(f"{result:g}" if isinstance(result, float) else str(result))
        self.button(box, "+", lambda: step(1), size=13).grid(row=0, column=3, sticky="nsew")
        entry = tk.Entry(box, textvariable=variable, justify="center", bg=DARK, fg=PALE,
                         font=self.font(15, True, "Consolas"), insertbackground=GOLD,
                         relief="flat", bd=0, width=1, highlightthickness=p(1),
                         highlightbackground="#473427", highlightcolor=GOLD)
        entry.grid(row=0, column=2, sticky="nsew", padx=p(2))
        self.button(box, "−", lambda: step(-1), size=13).grid(row=0, column=1, sticky="nsew")
        self.value_entries[label] = entry
        if variable is self.max_health_value:
            entry.bind("<FocusIn>", lambda _: self.status.set("生命上限按心设置，超过 10 心显示数值。设为 0 解除上限锁定。"))
        elif variable is self.min_health_value:
            entry.bind("<FocusIn>", lambda _: self.status.set("受伤时至少保留指定心数，不超过实际生命上限。设为 0 解除锁血。"))
        if variable is not self.diamond_value:
            entry.bind("<Return>", lambda _: command())

    def open_character_window(self):
        if self.character_window:
            self.character_window_search_entry.focus_set()
            self.request_character_skin_catalog(self.selected_character_id)
            return
        self._leave_slot()
        p = self.ui_px
        self.inventory.grid_remove()
        self.controls.grid_remove()
        self.character_window = gallery = tk.Frame(self.main, bg=BG)
        gallery.grid(row=0, column=0, sticky="nsew", padx=(0, p(18)))
        gallery.grid_propagate(False)
        self.character_window_status = self.status
        bar = tk.Frame(gallery, height=p(36), bg=BG)
        bar.pack(fill="x", pady=(p(4), p(12)))
        bar.pack_propagate(False)
        self.button(bar, "‹  返回道具库", self.close_character_window).pack(side="left", fill="y", ipadx=p(12))
        self.character_window_search = tk.StringVar()
        self.character_window_search_entry = self._search(bar, self.character_window_search, "搜索中文名或角色 ID")
        self.character_count = tk.Label(bar, bg=BG, fg=MUTED, font=self.font())
        self.character_count.pack(side="right")
        self.character_window_grid = grid = tk.Frame(gallery, bg=BG)
        grid.pack(fill="both", expand=True)
        for idx in range(5):
            grid.grid_columnconfigure(idx, weight=1, uniform="portrait")
        for idx in range(4):
            grid.grid_rowconfigure(idx, weight=1, uniform="portrait")

        self.character_window_skin_panel = detail = tk.Frame(
            self.main, bg=PANEL, padx=p(16), pady=p(10), highlightbackground=EDGE, highlightthickness=p(1))
        detail.grid(row=0, column=1, sticky="nsew")
        detail.grid_propagate(False)
        detail.grid_columnconfigure(0, weight=1)
        detail.grid_rowconfigure(4, weight=1)
        self.character_window_skin_title = tk.StringVar()
        self.character_window_skin_name = tk.StringVar()
        self.character_window_skin_status = tk.StringVar()
        tk.Label(detail, textvariable=self.character_window_skin_title, bg=PANEL, fg=GOLD,
                 font=self.font(19, True)).grid(row=0, column=0, pady=p(6))
        stage = tk.Frame(detail, bg=DARK, height=p(175))
        stage.grid(row=1, column=0, sticky="ew", pady=p(10))
        stage.pack_propagate(False)
        self.character_window_skin_preview = tk.Label(stage, bg=DARK, fg=PALE, font=self.font(25, True))
        self.character_window_skin_preview.pack(expand=True)
        tk.Label(stage, textvariable=self.character_window_skin_name, bg=DARK, fg=PALE,
                 font=self.font(15, True)).pack(pady=(0, p(10)))
        skill = tk.Frame(detail, bg=PANEL, height=p(108))
        skill.grid(row=2, column=0, sticky="ew", pady=(0, p(8)))
        skill.pack_propagate(False)
        self.skill_title = tk.Label(skill, bg=PANEL, fg=AQUA, font=self.font(15, True), anchor="w")
        self.skill_title.pack(fill="x")
        self.skill_text = tk.Label(skill, bg=PANEL, fg=TEXT, font=self.font(14), anchor="nw", justify="left")
        self.skill_text.pack(fill="both", expand=True, pady=(p(4), 0))
        skill.bind("<Configure>", lambda ev: self.skill_text.configure(wraplength=max(1, ev.width-p(6))))
        self._preview_skill(self.selected_character_id)
        strip = self._heading(detail, 3, "可用皮肤", "悬停看技能，点击切换角色")
        tk.Label(strip, textvariable=self.character_window_skin_status, bg=PANEL, fg=MUTED,
                 font=self.font(13)).pack(side="right")
        body = tk.Frame(detail, bg=PANEL)
        body.grid(row=4, column=0, sticky="nsew", pady=(p(8), 0))
        body.grid_rowconfigure(0, weight=1)
        body.grid_columnconfigure(0, weight=1)
        canvas = self.character_window_skin_canvas = tk.Canvas(body, bg=PANEL, highlightthickness=0, bd=0)
        canvas.grid(row=0, column=0, sticky="nsew")
        scroll = self.character_window_skin_scrollbar = ttk.Scrollbar(body, command=canvas.yview)
        scroll.grid(row=0, column=1, sticky="ns")
        canvas.configure(yscrollcommand=scroll.set)
        inner = self.character_window_skin_grid = tk.Frame(canvas, bg=PANEL)
        canvas.create_window(0, 0, window=inner, anchor="nw", tags="skins")
        inner.bind("<Configure>", self._skin_scroll_region)
        canvas.bind("<Configure>", lambda _: self.refresh_character_skin_panel_grid())
        canvas.bind("<MouseWheel>", self._scroll_skins)
        self.character_window_search.trace_add("write", self._render_characters)
        self.character_window_search_entry.bind("<Return>", lambda _: self._choose_character(
            self.character_window_matches[0][0]) if self.character_window_matches else None)
        self._render_characters()
        self.request_character_skin_catalog(self.selected_character_id)
        self.character_window_search_entry.focus_set()

    def _preview_skill(self, key):
        title, description = CHARACTER_SKILLS.get(key, ("角色技能", "暂无说明"))
        self.skill_title.configure(text=f"{self.character_display_name(key)}  ·  {title}")
        self.skill_text.configure(text=description)

    def _choose_character(self, key):
        self.request_character(key)
        self._preview_skill(key)
        self.request_character_skin_catalog(key)
        self._render_characters()
        self.character_window_skin_canvas.yview_moveto(0)

    def _portrait(self, parent, image, label, selected, command, compact=False):
        p = self.ui_px
        frame = tk.Frame(parent, bg=GOLD if selected else EDGE)
        button = tk.Button(frame, image=image or "", text=label, compound="top", bd=0,
                           font=self.font(13 if compact else 15, True), cursor="hand2",
                           fg=PALE if selected else TEXT, bg="#513523" if selected else "#2b2121",
                           activebackground=RAISED, activeforeground=GOLD, relief="flat",
                           command=command, wraplength=p(96))
        button.pack(fill="both", expand=True, padx=p(2) if selected else p(1), pady=p(2) if selected else p(1))
        button.bind("<Enter>", lambda _: frame.configure(bg=PALE))
        button.bind("<Leave>", lambda _: frame.configure(bg=GOLD if selected else EDGE))
        return frame, button

    def _render_characters(self, *_):
        grid = self.character_window_grid
        self.character_window_matches = self.catalog_matches(
            self.character_window_search.get().strip(), self.character_catalog)
        self.character_count.configure(text=f"{len(self.character_window_matches)} 位角色")
        for child in grid.winfo_children():
            child.destroy()
        self.character_window_buttons.clear()
        self.character_window_photos.clear()
        p = self.ui_px
        for idx, (key, name) in enumerate(self.character_window_matches):
            icon = self.character_icon(key, p(76), p(78))
            self.character_window_photos[key] = icon
            frame, button = self._portrait(grid, icon, name, key == self.selected_character_id,
                                           lambda k=key: self._choose_character(k))
            frame.grid(row=idx//5, column=idx%5, sticky="nsew", padx=p(3), pady=p(3))
            button.bind("<Enter>", lambda _, k=key: self._preview_skill(k), add="+")
            button.bind("<Leave>", lambda _: self._preview_skill(self.selected_character_id), add="+")
            self.character_window_buttons[key] = button
        if not self.character_window_matches:
            tk.Label(grid, text="没有匹配的角色", bg=BG, fg=MUTED, font=self.font(16)).grid(
                row=0, column=0, rowspan=4, columnspan=5)

    def _scroll_skins(self, event):
        canvas = self.character_window_skin_canvas
        if canvas.yview() != (0., 1.):
            canvas.yview_scroll(-1 if event.delta > 0 else 1, "units")

    def refresh_character_skin_panel_grid(self):
        canvas = self.character_window_skin_canvas
        inner = self.character_window_skin_grid
        if not canvas or canvas.winfo_width() < 2:
            return
        p = self.ui_px
        catalog = self.character_skin_catalog.get(self.selected_character_id, {})
        skins = catalog.get("skins", [])
        selected = catalog.get("requested") or catalog.get("selected") or next(
            (s["id"] for s in skins if s.get("default")), "")
        for child in inner.winfo_children():
            child.destroy()
        self.character_window_skin_buttons.clear()
        self.character_window_skin_photos.clear()
        if not skins:
            message = ("连接游戏后可查看和更换皮肤" if self.process_text.get() == "游戏未运行"
                       else "正在读取皮肤…" if not catalog.get("done") else "暂无可用皮肤")
            tk.Label(inner, text=message, bg=PANEL, fg=MUTED, font=self.font(14)).grid(
                row=0, column=0, columnspan=3, pady=p(30))
        for col in range(3):
            inner.grid_columnconfigure(col, weight=1, uniform="skin")
        for idx, skin in enumerate(skins):
            key = skin["id"]
            icon = self.character_skin_icon(self.selected_character_id, skin, p(65), p(68))
            self.character_window_skin_photos[key] = icon
            frame, button = self._portrait(
                inner, icon, skin.get("name") or key, selected == key,
                lambda k=key: self.request_character_skin(self.selected_character_id, k), True)
            frame.grid(row=idx//3, column=idx%3, sticky="nsew", padx=p(3), pady=p(3))
            button.bind("<MouseWheel>", self._scroll_skins)
            self.character_window_skin_buttons[key] = button
        canvas.itemconfigure("skins", width=canvas.winfo_width())
        self._skin_scroll_region()

    def _skin_scroll_region(self, _event=None):
        canvas = self.character_window_skin_canvas
        if not canvas:
            return
        canvas.configure(scrollregion=canvas.bbox("all"))
        scroll = self.character_window_skin_scrollbar
        if self.character_window_skin_grid.winfo_reqheight() > canvas.winfo_height():
            scroll.grid()
        else:
            scroll.grid_remove()

    def close_character_window(self):
        if not self.character_window:
            return
        self.character_window.destroy()
        self.character_window_search = None
        self.character_window_skin_panel.destroy()
        self.character_window = self.character_window_grid = None
        self.character_window_search_entry = self.character_window_status = None
        self.character_window_skin_canvas = self.character_window_skin_grid = None
        self.character_window_skin_scrollbar = self.character_window_skin_panel = None
        self.character_window_skin_preview = self.character_window_skin_name = None
        self.character_window_skin_title = self.character_window_skin_status = None
        self.character_window_photos.clear()
        self.character_window_buttons.clear()
        self.character_window_skin_photos.clear()
        self.character_window_skin_buttons.clear()
        self.inventory.grid()
        if not self.item_window:
            self.controls.grid()
        self.focus_set()


    def open_world_page(self):
        self._leave_slot()
        if self.world_page:
            self.world_page.lift()
            return
        self.world_page = WorldPage(self)
        self.world_page.place(relwidth=1, relheight=1)
        self.world_page.lift()
        self.world_page.focus_set()

    def close_world_page(self):
        if not self.world_page:
            return
        self.world_page.destroy()
        self.world_page = None
        self.focus_set()


class WorldPage(tk.Frame):
    def __init__(self, app):
        super().__init__(app.main, bg=BG)
        self.app = app
        self.grid_propagate(False)
        p = app.ui_px
        self.art = {}
        if app.game_dir:
            try:
                root = ET.parse(app.game_dir / "data/necrodancer.xml")
                for node in root.find("enemies"):
                    key = "".join(part.capitalize() for part in node.tag.split("_"))
                    if node.get("type", "1") != "1":
                        key += node.get("type")
                    sheet = node.find("spritesheet")
                    if sheet is not None and sheet.text:
                        self.art[key] = (sheet.text, int(sheet.get("frameW",24)), int(sheet.get("frameH",24)))
            except (OSError, ValueError, ET.ParseError, TypeError):
                pass
        self.art["GoldenLute"] = self.art.get("LuteDragon", ("entities/lute_boss_body.png", 68, 75))
        for key, image in zip(WALLS, WALL_IMAGES):
            self.art[key] = (f"level/{image}.png",24,48)
        self.icons = {}
        self.grid_columnconfigure(0,weight=1)
        self.grid_rowconfigure(1,weight=1)
        bar = tk.Frame(self,bg=BG,height=p(38))
        bar.grid(row=0,column=0,sticky="ew",pady=p(7))
        bar.pack_propagate(False)
        app.button(bar,"‹ 返回",app.close_world_page).pack(side="left",fill="y",ipadx=p(10))
        self.tabs = {}
        for key, label in (("boss","Boss 传送"),("enemy","小怪"),("wall","墙体")):
            btn = app.button(bar,label,lambda k=key:self.change(k))
            btn.pack(side="left",padx=(p(7),0),ipadx=p(14),fill="y")
            self.tabs[key]=btn
        self.query = tk.StringVar()
        self.search_entry = app._search(bar,self.query,"搜索名称或 ID")
        self.gallery = tk.Frame(self,bg=BG)
        self.gallery.grid(row=1,column=0,sticky="nsew",padx=(0,p(10)))
        self.gallery.grid_propagate(False)
        for i in range(5):
            self.gallery.grid_columnconfigure(i,weight=1,uniform="cells")
        for i in range(4):
            self.gallery.grid_rowconfigure(i,weight=1,uniform="cells")
        pager=tk.Frame(self,bg=BG,height=p(36))
        pager.grid(row=2,column=0,sticky="ew",pady=p(6))
        pager.pack_propagate(False)
        self.count=tk.Label(pager,bg=BG,fg=MUTED,font=app.font())
        self.count.pack(side="left")
        self.paging = {}
        for delta, title in ((1,"下一页 ▶"),(-1,"◀ 上一页")):
            btn = app.button(pager,title,lambda d=delta:self.turn(d))
            btn.pack(side="right",ipadx=p(10),fill="y",padx=p(6))
            self.paging[delta] = btn
        panel=tk.Frame(self,bg=PANEL,width=p(315),highlightbackground=EDGE,highlightthickness=1)
        panel.grid(row=0,column=1,rowspan=3,sticky="ns")
        panel.pack_propagate(False)
        def label(size,color,**kw):
            obj=tk.Label(panel,bg=PANEL,fg=color,font=app.font(size,True),wraplength=p(284),**kw)
            obj.pack(pady=p(5))
            return obj
        self.submit=app.button(panel,"召唤",self.send,primary=True,size=16)
        self.submit.pack(side="bottom",fill="x",padx=p(16),ipady=p(6),pady=p(9))
        tk.Frame(panel,bg=PANEL,height=1).pack(expand=True)
        self.title=label(20,GOLD)
        self.preview=label(13,TEXT)
        self.hint=label(13,MUTED)
        self.position_label=label(15,PALE,text="相对角色的位置")
        pad=self.position_pad=tk.Frame(panel,bg=PANEL)
        pad.pack()
        self.direction=(0,0)
        self.directions={}
        for i,arrow in enumerate("↖ ↑ ↗ ← 自动 → ↙ ↓ ↘".split()):
            pos=(i%3-1,i//3-1)
            btn=app.button(pad,arrow,lambda v=pos:self.point(v),size=15,width=5)
            btn.grid(row=i//3,column=i%3,padx=p(2),pady=p(2),ipady=p(4))
            self.directions[pos]=btn
        self.point((0,0))
        self.distance=tk.IntVar(value=2)
        self.distance_scale=tk.Scale(panel,from_=1,to=8,orient="horizontal",variable=self.distance,
                 bg=PANEL,fg=TEXT,troughcolor=DARK,activebackground=GOLD,highlightthickness=0,
                 label="距离（格）",font=app.font(13),length=p(230))
        self.distance_scale.pack(pady=p(5))
        self.spacer=tk.Frame(panel,bg=PANEL,height=1)
        self.spacer.pack(expand=True)
        self.query.trace_add("write",lambda *_:self.render(0))
        self.change("boss")

    def icon(self,key,size):
        if key == "NextBoss":
            if (key,size) not in self.icons:
                tile=Image.new("RGBA",(24,24))
                draw=ImageDraw.Draw(tile)
                for i in range(4):
                    draw.rectangle((2+4*i,7+4*i,6+4*i,9+4*i),fill=GOLD)
                draw.polygon([(12,3),(16,3),(16,7),(19,7),(14,12),(9,7),(12,7)],fill=AQUA)
                dim=self.app.ui_px(size)
                self.icons[key,size]=ImageTk.PhotoImage(tile.resize((dim,dim),Image.Resampling.NEAREST))
            return self.icons[key,size]
        if key not in self.art or not self.app.game_dir:
            return None
        if (key,size) not in self.icons:
            path,w,h=self.art[key]
            base=(self.app.game_dir/"data").resolve()
            source=(base/path).resolve()
            if not source.is_relative_to(base) or not 0<w<=512 or not 0<h<=512:
                return None
            try:
                with Image.open(source) as im:
                    frame=im.convert("RGBA").crop((0,0,w,h))
                frame=frame.crop(frame.getbbox())
                ratio=self.app.ui_px(size)/max(frame.size)
                pic=frame.resize(tuple(max(1,round(x*ratio)) for x in frame.size),Image.Resampling.NEAREST)
                self.icons[key,size]=ImageTk.PhotoImage(pic)
            except (OSError,ValueError):
                return None
        return self.icons[key,size]

    def point(self,pos):
        self.direction=pos
        for key,button in self.directions.items():
            button.configure(fg=AQUA if key==pos else TEXT,relief="sunken" if key==pos else "flat")

    def change(self,kind):
        self.kind=kind
        for key,button in self.tabs.items():
            button.configure(fg=AQUA if key==kind else PALE)
        for widget in (self.position_label,self.position_pad,self.distance_scale):
            widget.pack_forget()
        if kind != "boss":
            gap=self.app.ui_px(5)
            self.position_label.pack(before=self.spacer,pady=gap)
            self.position_pad.pack(before=self.spacer)
            self.distance_scale.pack(before=self.spacer,pady=gap)
        self.hint.configure(text={"boss":"传送会离开当前楼层。指定 Boss 未排入本局时临时替换关卡。剧情机制可能受角色限制。","enemy":"自动找位会优先选择指定距离的空地。","wall":"仅放置在空地。注意给自己留出退路。"}[kind])
        self.query.set("")

    def turn(self,delta):
        if 0 <= self.page + delta < self.pages:
            self.render(self.page+delta)

    def render(self,page):
        q=self.query.get().strip().casefold()
        matches=[k for k,v in GROUPS[self.kind].items() if q in (k+v).casefold()]
        cols, rows = {"boss": (4,3), "enemy": (5,4), "wall": (4,2)}[self.kind]
        for i in range(5):
            self.gallery.grid_columnconfigure(i,weight=int(i<cols),uniform="cells" if i<cols else "")
        for i in range(4):
            self.gallery.grid_rowconfigure(i,weight=int(i<rows),uniform="cells" if i<rows else "")
        capacity=cols*rows
        self.pages=pages=max(1,math.ceil(len(matches)/capacity))
        self.page=max(0,min(page,pages-1))
        for delta,btn in self.paging.items():
            btn.configure(state="normal" if 0 <= self.page+delta < pages else "disabled")
        self.count.configure(text=f"共 {len(matches)} 种     {self.page+1} / {pages}")
        for child in self.gallery.winfo_children():
            child.destroy()
        self.tiles={}
        p=self.app.ui_px
        for i,k in enumerate(matches[self.page*capacity:(self.page+1)*capacity]):
            frame,btn=self.app._portrait(self.gallery,self.icon(k,60 if self.kind=="enemy" else 78),GROUPS[self.kind][k],False,
                                         lambda key=k:self.select(key),True)
            frame.grid(row=i//cols,column=i%cols,sticky="nsew",padx=p(3),pady=p(3))
            btn.bind("<MouseWheel>",lambda e:self.turn(-1 if e.delta>0 else 1))
            btn.bind("<Leave>",lambda e,f=frame,v=k:f.configure(bg=GOLD if v==self.selected else EDGE))
            self.tiles[k]=frame
        self.select(next(iter(self.tiles),None))

    def select(self,key):
        self.selected=key
        for k,frame in self.tiles.items():
            frame.configure(bg=GOLD if k==key else EDGE)
            frame.winfo_children()[0].configure(bg="#513523" if k==key else "#2b2121")
        self.title.configure(text=GROUPS[self.kind].get(key,"没有匹配的目标"))
        self.preview.configure(image=self.icon(key,116 if self.kind=="boss" else 90) or "",compound="top",text=key or "")
        self.submit.configure(text={"boss":"传送到 Boss 关卡","wall":"放置墙体","enemy":"召唤"}[self.kind],state="normal" if key else "disabled")

    def send(self):
        if self.kind == "boss":
            self.app.request_world("boss",self.selected,0,0,1)
        else:
            self.app.request_world(self.kind,self.selected,*self.direction,self.distance.get())
