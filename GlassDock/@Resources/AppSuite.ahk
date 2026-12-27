; GlassDock app grid.  Win = open/close   Ctrl+Alt+B = Windows taskbar   Ctrl+Alt+N = shortcut note
#Requires AutoHotkey v2.0
#SingleInstance Off
Persistent
DetectHiddenWindows true
SetWinDelay -1
global HOST := "GlassAppsHost_7f3"
global STAMP := A_ScriptDir "\running.txt"
arg := A_Args.Length ? A_Args[1] : ""
if WinExist(HOST) {
    if (arg = "toggle") {
        DllCall("AllowSetForegroundWindow", "uint", 0xFFFFFFFF)
        PostMessage(0x5555, 0, 0, , HOST)
        ExitApp
    }
    if (arg = "ensure" && FileExist(STAMP) && FileRead(STAMP) = FileGetTime(A_ScriptFullPath))
        ExitApp   ; already running this version
    ProcessClose(WinGetPID(HOST))
    Sleep 200
}
hostGui := Gui(, HOST)
try FileDelete(STAMP)
FileAppend(FileGetTime(A_ScriptFullPath), STAMP)
OnMessage(0x5557, (wp, *) => (SetTimer(MusicKey.Bind(wp), -1), 0))
OnMessage(0x5558, (wp, *) => (SetTimer(DockMenu.Bind(wp), -1), 0))
OnMessage(0x5559, (*) => (SetTimer(QuickMenu, -1), 0))
OnMessage(0x555A, (*) => (SetTimer(() => Send("#n"), -1), 0))
OnMessage(0x555B, (*) => (SetTimer(TrayPalette, -1), 0))
OnMessage(0x555C, (*) => (SetTimer(BackMenu, -1), 0))
OnMessage(0x555D, (wp, *) => (SetTimer(DeskMsg.Bind(wp), -1), 0))
OnMessage(0x7E, (*) => (SetTimer(ScreenCheck, -2500), 0))
OnMessage(0x555E, GlassGrab)
OnMessage(0x555F, (*) => (SetTimer(SwapGlass, -1), 0))
OnMessage(0x5560, GlassGrab)
OnMessage(0x5562, (*) => (GlassStop(), 0))
OnMessage(0x5561, (*) => (SetTimer(OpenPick, -10), 0))
; dark menus to match
try DllCall(DllCall("GetProcAddress", "ptr", DllCall("LoadLibrary", "str", "uxtheme", "ptr"), "ptr", 135, "ptr"), "int", 2)
OnMessage(0x5555, (*) => (SetTimer(Toggle, -10), 0))
OnMessage(0x5556, (wp, *) => (SetTimer(DockClick.Bind(wp), -1), 0))

; ---------- setup ----------
global W := A_ScreenWidth, H := A_ScreenHeight, K := A_ScreenHeight / 1080
global COLS := 7, ROWS := 4, CW := Round(200 * K), CH := Round(163 * K), IC := Round(84 * K)
global GX := (W - COLS * CW) // 2, GY := Round(248 * K)
global apps := [], view := [], query := "", page := 0, sel := 0, isOpen := false, busy := false
global loadAt := 0, lastScan := 0, barHidden := true, ih := 0
global DULL := "i)^(component services|computer management|event viewer|iscsi|odbc|performance monitor|resource monitor|services$|registry editor|system configuration|system information|recovery ?drive|defragment|disk clean|steps recorder|character map|windows memory|task scheduler|autohotkey window spy|print management|local security|windows defender firewall|git (cmd|gui)|spreadsheet compare|skype for business recording|power automate troubleshooter|xps viewer|windows tools|remoteapp)"
global BTN := [["Task Manager", "taskmgr.exe"], ["Settings", "ms-settings:"], ["Lock", "lock"], ["Sleep", "sleep"], ["Sign out", "out"], ["Restart", "restart"], ["Shut down", "off"]]
global cards := [], uses := Map(), USEFILE := A_ScriptDir "\usage.ini", slots := [], slotAt := 0, lastWin := 0, flagStr := "", flagAt := 0, ids := Map(), downX := 0
global peekTo := 0, song := "", songState := 0, APPDIR := A_ScriptDir "\..\Apps"

DllCall("LoadLibrary", "str", "gdiplus")
si := Buffer(24, 0), NumPut("uint", 1, si)
DllCall("gdiplus\GdiplusStartup", "ptr*", &gtok := 0, "ptr", si, "ptr", 0)
bi := Buffer(40, 0)
NumPut("uint", 40, "int", W, "int", -H, "ushort", 1, "ushort", 32, bi)
global mdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
global dib := DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
DllCall("SelectObject", "ptr", mdc, "ptr", dib)
DllCall("gdiplus\GdipCreateFromHDC", "ptr", mdc, "ptr*", &G := 0)
DllCall("gdiplus\GdipSetSmoothingMode", "ptr", G, "int", 4)
DllCall("gdiplus\GdipSetInterpolationMode", "ptr", G, "int", 7)
DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", G, "int", 3)
global bdc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
DllCall("SelectObject", "ptr", bdc, "ptr", DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", 0, "ptr", 0, "uint", 0, "ptr"))
; grid fonts: name, file in GridFonts, size of app names, size of big text
global FONTS := [["Nunito", "Nunito.ttf", 16.5, 21], ["Figtree", "Figtree.ttf", 16, 21], ["Poppins", "Poppins.ttf", 15, 19.5], ["Jakarta", "Jakarta.ttf", 15, 19.5], ["Outfit", "Outfit.ttf", 16.5, 21], ["Segoe", "", 15, 20]]
global fontNo := 1, fSmall := 0, fBig := 0, picking := false, dirty := false, openNow := []
UseFont(IniRead(A_ScriptDir "\..\GlassDock.ini", "Variables", "Font", 4))
DllCall("gdiplus\GdipCreateStringFormat", "int", 0x1000, "int", 0, "ptr*", &fmt := 0)
DllCall("gdiplus\GdipSetStringFormatAlign", "ptr", fmt, "int", 1)
DllCall("gdiplus\GdipSetStringFormatLineAlign", "ptr", fmt, "int", 1)
DllCall("gdiplus\GdipSetStringFormatTrimming", "ptr", fmt, "int", 3)

win := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x80000", "GlassApps")
OnMessage(0x0202, OnClick), OnMessage(0x0200, OnMove), OnMessage(0x0201, OnDown), OnMessage(0x020A, OnWheel), OnMessage(0x020E, OnHWheel), OnMessage(0x0205, OnRight), OnMessage(0x0006, OnActivate)

A_TrayMenu.Delete()
A_TrayMenu.Add("Open app grid", (*) => Toggle())
A_TrayMenu.Add("Show / hide Windows taskbar", (*) => FlipBar())
A_TrayMenu.Add("Exit (normal Windows key and taskbar)", (*) => ExitApp())
A_IconTip := "GlassDock app grid"
OnExit((*) => (SetBar(false), 0))
SetTimer(KeepBar, 1500)
SetTimer(Track, 250)
SetTimer(Flags, 1000)
SetTimer(BlueTick, 5000)
SetTimer(Sharp, -2500)
SetTimer(DragTick, 150)
SetBar(true)
SetTimer(Scan, -50)
if (arg = "toggle")
    SetTimer(Toggle, -600)

OnError((e, m) => (FileAppend(e.Message " | " e.Extra " | line " e.Line "`n", A_ScriptDir "\errors.log"), 1))
; ---------- keys ----------
~LWin::Send("{Blind}{vkE8}")
~RWin::Send("{Blind}{vkE8}")
~LWin Up::WinTap("LWin")
~RWin Up::WinTap("RWin")
^!b::FlipBar()
^!g::SwapGlass()
#x::QuickMenu()
#d::ShowDesk()
loop 9
    Hotkey("#" A_Index, ((i, *) => SetTimer(DockClick.Bind(i), -1)).Bind(A_Index))
^!n::Bang('[!ToggleConfig "GlassDock\Note" "Note.ini"]')
WinTap(key) {
    if (A_PriorKey = key)
        Toggle()
}

; ---------- Windows taskbar ----------
SetBar(hide) {
    for c in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"]
        for h in WinGetList("ahk_class " c)
            try hide ? WinHide(h) : WinShow(h)
}
KeepBar() {
    if (barHidden && A_TickCount > peekTo)
        for c in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"]   ; second screens get their own taskbar
            for h in WinGetList("ahk_class " c)
                if DllCall("IsWindowVisible", "ptr", h)
                    try WinHide(h)
}
FlipBar() {
    global barHidden := !barHidden
    SetBar(barHidden)
}

; ---------- grid font ----------
UseFont(num) {
    global fontNo, fSmall, fBig
    fontNo := Max(1, Min(FONTS.Length, Integer(num))), f := FONTS[fontNo], fam := 0
    if (f[2] != "") {   ; loaded from the file, so nothing has to be installed in Windows
        DllCall("gdiplus\GdipNewPrivateFontCollection", "ptr*", &col := 0)
        if !DllCall("gdiplus\GdipPrivateAddFontFile", "ptr", col, "wstr", A_ScriptDir "\GridFonts\" f[2])
            DllCall("gdiplus\GdipGetFontCollectionFamilyList", "ptr", col, "int", 1, "ptr*", &fam, "int*", &got := 0)
    }
    if !fam
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "wstr", "Segoe UI", "ptr", 0, "ptr*", &fam)
    DllCall("gdiplus\GdipSetTextRenderingHint", "ptr", G, "int", f[2] = "" ? 3 : 4)
    for o in [fSmall, fBig]
        if o
            DllCall("gdiplus\GdipDeleteFont", "ptr", o)
    DllCall("gdiplus\GdipCreateFont", "ptr", fam, "float", f[3] * K, "int", 0, "int", 2, "ptr*", &fSmall)
    DllCall("gdiplus\GdipCreateFont", "ptr", fam, "float", f[4] * K, "int", 0, "int", 2, "ptr*", &fBig)
}
NextFont() {
    UseFont(Mod(fontNo, FONTS.Length) + 1)
    IniWrite(fontNo, A_ScriptDir "\..\GlassDock.ini", "Variables", "Font")
    Draw()
}
FontRect() => [W - 196 * K, 98 * K, 156 * K, 52 * K]

; ---------- app list ----------
Scan() {
    global apps, loadAt, lastScan
    found := Map(), keys := ""
    skip := "i)uninstall|manual|\bfaqs?\b|release notes|website|documentation|on the web|read ?me|\bhelp\b|reset preferences|skinned|telemetry|language preferences|online doc|module docs|pydoc"
    try {
        for it in ComObject("Shell.Application").NameSpace("shell:AppsFolder").Items {
            n := it.Name, id := it.Path, low := StrLower(n)
            if (n = "" || (found.Has(low) && !(InStr(id, "!") && !InStr(found[low].id, "!"))) || RegExMatch(n, skip) || RegExMatch(id, "i)^https?:|\.(chm|pdf|txt|url|html?)$"))
                continue
            found[low] := {name: n, id: id, bmp: 0, buf: 0}
            if !InStr("`n" keys, "`n" low "`n")
                keys .= low "`n"
        }
    }
    old := Map()
    for a in apps
        old[a.id] := a
    list := []
    loop parse Sort(RTrim(keys, "`n")), "`n" {
        if (A_LoopField = "")
            continue
        a := found[A_LoopField]
        list.Push(old.Has(a.id) ? old[a.id] : a)
    }
    for a in list
        uses[a.id] := Integer(IniRead(USEFILE, "uses", RegExReplace(a.name, "[=\[\]]"), 0))
    apps := list, loadAt := 1, lastScan := A_TickCount
    Filter()
    SetTimer(LoadSome, 15)
    if (!FileExist(A_ScriptDir "\pins.txt") && apps.Length)
        ImportPins()
    else if !Paths().Length
        Starter(), DockRefresh()
}
Starter() {   ; an empty dock would have nothing to hover, so it always keeps one app
    DirCreate(APPDIR)
    try FileCreateShortcut(A_WinDir "\explorer.exe", APPDIR "\01 File Explorer.lnk")
}
LoadSome() {
    global loadAt
    loop 4 {
        if (loadAt > apps.Length) {
            SetTimer(LoadSome, 0)
            if isOpen
                Draw()
            return
        }
        if !apps[loadAt].bmp
            try LoadIcon(apps[loadAt])
        loadAt++
    }
    if (isOpen && Mod(loadAt, 12) < 4)
        Draw()
}
LoadIcon(a, S := 0) {
    S := S ? S : IC
    iid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "str", "{BCC18B79-BA16-442F-80C4-8A59C30C463B}", "ptr", iid)
    if DllCall("shell32\SHCreateItemFromParsingName", "str", "shell:AppsFolder\" a.id, "ptr", 0, "ptr", iid, "ptr*", &p := 0)
        return
    hb := 0
    try ComCall(3, p, "int64", S | (S << 32), "int", 4, "ptr*", &hb)
    ObjRelease(p)
    if !hb
        return
    bm := Buffer(32, 0)
    DllCall("GetObject", "ptr", hb, "int", 32, "ptr", bm)
    bw := NumGet(bm, 4, "int"), bh := Abs(NumGet(bm, 8, "int"))
    hd := Buffer(40, 0)
    NumPut("uint", 40, "int", bw, "int", -bh, "ushort", 1, "ushort", 32, hd)
    a.buf := Buffer(bw * bh * 4, 0)
    dc := DllCall("GetDC", "ptr", 0, "ptr")
    DllCall("GetDIBits", "ptr", dc, "ptr", hb, "uint", 0, "uint", bh, "ptr", a.buf, "ptr", hd, "uint", 0)
    DllCall("ReleaseDC", "ptr", 0, "ptr", dc)
    DllCall("DeleteObject", "ptr", hb)
    al(x, y) => NumGet(a.buf, (y * bw + x) * 4 + 3, "uchar")
    ; Windows draws a thin frame round old, small icons: ask for the plain 48px one instead
    if (S > 48 && bw > 48 && al(0, bh // 2) && al(bw // 2, 0) && !al(4, bh // 2) && !al(bw // 2, 4))
        return LoadIcon(a, 48)
    a.sz := S = 48 ? Round(64 * K) : IC
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "int", bw, "int", bh, "int", bw * 4, "int", 0x26200A, "ptr", a.buf, "ptr*", &b := 0)
    a.bmp := b
}
Filter() {
    global view, page, sel
    first := [], rest := []
    for a in apps {
        if (query = "") {
            if !RegExMatch(a.name, DULL)
                first.Push(a)
        }
        else if (InStr(a.name, query) = 1 || InStr(a.name, " " query))
            first.Push(a)
        else if InStr(a.name, query)
            rest.Push(a)
    }
    first.Push(rest*)
    if (picking && query = "") {   ; adding to the dock: whatever is open right now comes first
        top := []
        for id in openNow
            for i, a in first
                if (a.id = id) {
                    top.Push(first.RemoveAt(i))
                    break
                }
        top.Push(first*)
        first := top
    } else if (query = "") {   ; first row: the apps opened most from here
        top := []
        loop COLS {
            best := 0
            for i, a in first
                if (uses[a.id] > (best ? uses[first[best].id] : 0))
                    best := i
            if !best
                break
            top.Push(first.RemoveAt(best))
        }
        top.Push(first*)
        first := top
    }
    view := first, page := 0, sel := (query != "" && view.Length) ? 1 : 0
}

; ---------- open / close ----------
Toggle() {
    if busy
        return
    isOpen ? CloseGrid() : OpenGrid()
}
OpenPick() {   ; the grid as a tick list: click an app to put it on the dock or take it off
    if busy
        return
    if isOpen
        CloseGrid()
    OpenGrid(true)
}
OpenApps() {   ; open apps that are not on the dock yet
    out := []
    for u in UserWindows() {
        aid := AppId(u.id)
        for a in apps
            if ((a.id = aid || SubStr(a.id, -StrLen(u.exe) - 1) = "\" u.exe || u.title = a.name || SubStr(u.title, -StrLen(a.name) - 3) = " - " a.name) && !Pinned(a.name)) {
                out.Push(a.id)
                break
            }
    }
    return out
}
TogglePin(a) {
    global dirty := true
    if (f := Pinned(a.name)) {
        try FileRecycle(f)
        Renumber(Paths())
    } else if (slots.Length < 40)
        MakeLnk(a.id, APPDIR "\" Format("{:02}", Paths().Length + 1) " " Clean(a.name) ".lnk")
    LoadSlots(), Draw()
}
OpenGrid(pick := false) {
    global isOpen, busy, query, ih, picking, openNow
    busy := true, query := "", picking := pick
    if pick
        LoadSlots(), openNow := OpenApps()
    Filter()
    WinCards()
    MakeBack()
    Draw(0)
    win.Show("x0 y0 w" W " h" H)
    try WinActivate(win.Hwnd)
    loop 8 {
        Push(Round(255 * A_Index / 8))
        Sleep 8
    }
    ih := InputHook("L1000")
    ih.BackspaceIsUndo := false
    ih.KeyOpt("{Esc}{Enter}{NumpadEnter}{Backspace}{Left}{Right}{Up}{Down}{PgUp}{PgDn}{Tab}", "NS")
    ih.OnChar := OnChar
    ih.OnKeyDown := OnKey
    ih.Start()
    isOpen := true, busy := false
}
CloseGrid() {
    global isOpen, busy, dirty
    if !isOpen
        return
    isOpen := false, busy := true
    ih.Stop()
    loop 6 {
        Push(Round(255 * (6 - A_Index) / 6))
        Sleep 8
    }
    win.Hide()
    busy := false
    if dirty
        dirty := false, DockRefresh()
    if (A_TickCount - lastScan > 1800000)
        SetTimer(Scan, -500)
}
Launch(i) {
    if picking {
        if (i > 0 && i <= view.Length)
            TogglePin(view[i])
        return
    }
    if (i < 1 || i > view.Length) {
        if (query != "")
            DoCard(1)
        return
    }
    a := view[i], uses[a.id] += 1
    try IniWrite(uses[a.id], USEFILE, "uses", RegExReplace(a.name, "[=\[\]]"))
    CloseGrid()
    try Run('explorer.exe "shell:AppsFolder\' a.id '"')
}
DoCard(i) {
    if (i > CardList().Length)
        return
    c := CardList()[i], q := query
    CloseGrid()
    if (c.kind = "done")
        return
    if (c.kind = "win")
        try WinActivate(c.id)
    if (c.kind = "web")
        Run("https://www.google.com/search?q=" Enc(q))
    if (c.kind = "file") {
        ev := A_ProgramFiles "\Everything\Everything.exe"
        if FileExist(ev)
            Run('"' ev '" -s "' StrReplace(q, '"') '"')
        else
            Run("search-ms:query=" Enc(q))
    }
}
Enc(q) {
    b := Buffer(StrPut(q, "UTF-8")), n := StrPut(q, b, "UTF-8") - 1, o := ""
    loop n
        o .= Format("%{:02X}", NumGet(b, A_Index - 1, "uchar"))
    return o
}
CardList() {
    if picking
        return [{kind: "done", title: "Done", bmp: 0}]
    if (query = "")
        return cards
    return [{kind: "web", title: 'Search the web for "' query '"', bmp: 0}, {kind: "file", title: 'Find files named "' query '"', bmp: 0}]
}
CardRect(i, n) {
    cw2 := (query = "" || picking ? 218 : 380) * K, gap := 12 * K, tot := n * cw2 + (n - 1) * gap
    return [(W - tot) / 2 + (i - 1) * (cw2 + gap), 174 * K, cw2, 46 * K]
}
WinCards() {
    global cards
    for c in cards
        if c.bmp
            DllCall("gdiplus\GdipDisposeImage", "ptr", c.bmp)
    cards := []
    for u in UserWindows() {
        if (cards.Length = 6)
            break
        ic := 0, b := 0
        DllCall("SendMessageTimeout", "ptr", u.id, "uint", 0x7F, "ptr", 1, "ptr", 0, "uint", 2, "uint", 60, "ptr*", &ic)
        if !ic
            ic := DllCall("GetClassLongPtr", "ptr", u.id, "int", -14, "ptr")
        if ic
            DllCall("gdiplus\GdipCreateBitmapFromHICON", "ptr", ic, "ptr*", &b)
        cards.Push({kind: "win", id: u.id, title: u.title, bmp: b})
    }
}

; ---------- open windows and dock dots ----------
UserWindows() {
    DetectHiddenWindows false
    out := []
    for u in WinGetList() {
        try {
            ex := WinGetExStyle(u), t := WinGetTitle(u), c := WinGetClass(u), e := WinGetProcessName(u)
            if (t = "" || (ex & 0x80) || (DllCall("GetWindow", "ptr", u, "uint", 4, "ptr") && !(ex & 0x40000)))
                continue
            if (c = "Progman" || c = "WorkerW" || e = "Rainmeter.exe" || t = "GlassApps")
                continue
            DllCall("dwmapi\DwmGetWindowAttribute", "ptr", u, "uint", 14, "uint*", &ck := 0, "uint", 4)
            if !ck
                out.Push({id: u, title: t, cls: c, exe: e})
        }
    }
    DetectHiddenWindows true
    return out
}
AppId(u) {   ; tells installed web apps (YouTube...) apart from normal browser windows
    if ids.Has(u)
        return ids[u]
    g1 := Buffer(16), pk := Buffer(20), pv := Buffer(24, 0), o := ""
    DllCall("ole32\CLSIDFromString", "str", "{886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99}", "ptr", g1)
    DllCall("ole32\CLSIDFromString", "str", "{9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3}", "ptr", pk)
    NumPut("uint", 5, pk, 16)
    if !DllCall("shell32\SHGetPropertyStoreForWindow", "ptr", u, "ptr", g1, "ptr*", &ps := 0) {
        try ComCall(5, ps, "ptr", pk, "ptr", pv)
        if (NumGet(pv, 0, "ushort") = 31)
            o := StrGet(NumGet(pv, 8, "ptr"), "UTF-16")
        DllCall("ole32\PropVariantClear", "ptr", pv)
        ObjRelease(ps)
    }
    if (o = "") {   ; Store apps carry their id on the process instead
        hp := DllCall("OpenProcess", "uint", 0x1000, "int", 0, "uint", WinGetPID(u), "ptr")
        nb := Buffer(520, 0), ln := 256
        if (hp && !DllCall("GetApplicationUserModelId", "ptr", hp, "uint*", &ln, "ptr", nb))
            o := StrGet(nb, "UTF-16")
        if hp
            DllCall("CloseHandle", "ptr", hp)
    }
    return ids[u] := o
}
LoadSlots() {
    global slots, slotAt
    slots := [], slotAt := A_TickCount, names := ""
    loop files A_ScriptDir "\..\Apps\*.*"
        if (A_LoopFileExt = "lnk" || A_LoopFileExt = "url")
            names .= A_LoopFileFullPath "`n"
    loop parse Sort(RTrim(names, "`n"), "CLogical"), "`n" {
        t := "", ar := ""
        try FileGetShortcut(A_LoopField, &t, , &ar)
        SplitPath(t, &e)
        o := {path: A_LoopField, exe: e, crx: "", id: t = "" ? LnkId(A_LoopField) : "", folder: InStr(A_LoopField, "File Explorer") ? 1 : 0}
        if RegExMatch(ar, "app-id=(\w+)", &m)
            o.crx := SubStr(m[1], 1, 8)
        if RegExMatch(ar, 'processStart "?([^" ]+)', &m)
            o.exe := m[1]
        slots.Push(o)
    }
}
Match(sl, list) {
    out := []
    for u in list {
        if sl.folder
            ok := u.cls = "CabinetWClass"
        else if sl.id
            ok := AppId(u.id) = sl.id
        else if sl.crx
            ok := InStr(AppId(u.id), "_crx_" sl.crx)
        else
            ok := sl.exe != "" && u.exe = sl.exe && !(u.exe ~= "i)^(brave|chrome|msedge)\.exe$" && InStr(AppId(u.id), "_crx_"))
        if ok
            out.Push(u.id)
    }
    return out
}
Flags() {
    global flagStr, flagAt
    if (isOpen || busy)
        return
    if (A_TickCount - slotAt > 10000 || !slots.Length)
        LoadSlots()
    MusicTick(A_TickCount - flagAt > 8000)
    list := UserWindows(), f := ""
    for sl in slots
        f .= Match(sl, list).Length ? "1" : "0"
    if (f != flagStr || A_TickCount - flagAt > 8000) {
        flagStr := f, flagAt := A_TickCount
        Bang('[!CommandMeasure mDock "Running(`'' f '`')" "GlassDock"]')
    }
}
Track() {
    global lastWin
    DetectHiddenWindows false
    u := WinExist("A")
    try if (u && WinGetProcessName(u) != "Rainmeter.exe")
        lastWin := u
}
DockClick(i) {
    if (i < 1 || i > slots.Length)
        return
    m := Match(slots[i], UserWindows()), DetectHiddenWindows(true)
    if !m.Length
        return Run('"' slots[i].path '"')
    for u in m
        if (u = lastWin) {
            if (m.Length = 1)
                WinMinimize(u)
            else
                WinActivate(m[m.Length])
            return
        }
    WinActivate(m[1])
}
; ---------- music ----------
SpotifyWin() {
    for u in WinGetList("ahk_exe Spotify.exe")
        try if (WinGetTitle(u) != "" && InStr(WinGetClass(u), "Chrome_WidgetWin"))
            return u
    return 0
}
MusicTick(again) {
    global song, songState
    static sent := ""
    u := SpotifyWin(), t := ""
    try t := u ? WinGetTitle(u) : ""
    if !u
        songState := 0
    else if InStr(t, " - ")
        songState := 2, song := t
    else
        songState := 1
    now := songState "|" song
    if (now = sent && !again)
        return
    sent := now
    if songState {
        clean := song
        for pair in [['"', "'"], ["[", "("], ["]", ")"], ["#", ""], ["%", ""]]
            clean := StrReplace(clean, pair[1], pair[2])
        k := InStr(clean, " - ")
        who := k ? SubStr(clean, 1, k - 1) : "Press play", what := k ? SubStr(clean, k + 3) : "Spotify"
        Bang('[!SetOption TSong Text "' what '" GlassDock]')
        Bang('[!SetOption TArtist Text "' who '" GlassDock]')
        Bang('[!SetVariable Song "' what "  by  " who '" GlassDock]')
    }
    Bang('[!CommandMeasure mDock "Music(' songState ')" GlassDock]')
}
MusicKey(k) {
    u := SpotifyWin()
    if (k = 4) {
        for sl in slots
            if InStr(sl.path, "Spotify")
                return DockClick(A_Index)
        return
    }
    if u
        PostMessage(0x319, 0, [12, 14, 11][k] << 16, , u)
    SetTimer(() => MusicTick(true), -400)
}

; ---------- full resolution ----------
Sharp() {   ; Rainmeter draws at 100% and gets stretched unless Windows is told it handles scaling itself
    dock := WinExist("GlassDock.ini ahk_class RainmeterMeterWindow")
    if !dock
        return SetTimer(Sharp, -3000)
    exe := WinGetProcessPath(dock), key := "HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers"
    if !InStr(RegRead(key, exe, ""), "DPIAWARE") {
        RegWrite("~ HIGHDPIAWARE", "REG_SZ", key, exe)
        pid := WinGetPID(dock)
        Bang('[!Quit]')
        ProcessWaitClose(pid, 8)
        Sleep 800
        Run('"' exe '"')
        return SetTimer(Sharp, -6000)
    }
    aware := DllCall("GetAwarenessFromDpiAwarenessContext", "ptr", DllCall("GetWindowDpiAwarenessContext", "ptr", dock, "ptr"), "int")
    want := aware > 0 ? Round(A_ScreenDPI / 96, 3) : 1
    f1 := A_ScriptDir "\..\GlassDock.ini", f2 := A_ScriptDir "\..\Note\Note.ini"
    if (Number(IniRead(f1, "Variables", "K", 1)) = want)
        return
    IniWrite(want, f1, "Variables", "K"), IniWrite(want, f2, "Variables", "K"), IniWrite(0, f2, "Variables", "Placed")
    Bang('[!Refresh GlassDock]'), Bang('[!Refresh "GlassDock\Note"]')
}

; ---------- screens plugged in, unplugged or resized ----------
Screens() {
    o := MonitorGetPrimary() "|" A_ScreenDPI
    loop MonitorGetCount()
        MonitorGet(A_Index, &x1, &y1, &x2, &y2), o .= "|" x1 "," y1 "," x2 "," y2
    return o
}
global layoutNow := Screens()
ScreenCheck() {   ; everything is sized for the main screen, so start fresh if the layout changed
    if (Screens() = layoutNow)
        return
    try FileDelete(STAMP)          ; makes the dock restart this script too
    Bang('[!Refresh GlassDock]')
}

; ---------- glass ----------
SetGlass(v) {
    IniWrite(v, A_ScriptDir "\..\GlassDock.ini", "Variables", "Glass")
    Bang('[!Refresh GlassDock]')
}
SwapGlass() => SetGlass(IniRead(A_ScriptDir "\..\GlassDock.ini", "Variables", "Glass", 3) = 4 ? 3 : 4)
Canvas(cw3, ch3) {
    sd := DllCall("GetDC", "ptr", 0, "ptr"), o := {w: Max(1, cw3), h: Max(1, ch3)}
    o.dc := DllCall("CreateCompatibleDC", "ptr", sd, "ptr"), o.bm := DllCall("CreateCompatibleBitmap", "ptr", sd, "int", o.w, "int", o.h, "ptr")
    o.old := DllCall("SelectObject", "ptr", o.dc, "ptr", o.bm, "ptr")
    DllCall("SetStretchBltMode", "ptr", o.dc, "int", 4), DllCall("SetBrushOrgEx", "ptr", o.dc, "int", 0, "int", 0, "ptr", 0)
    DllCall("ReleaseDC", "ptr", 0, "ptr", sd)
    return o
}
Drop(list*) {
    for o in list
        DllCall("SelectObject", "ptr", o.dc, "ptr", o.old), DllCall("DeleteObject", "ptr", o.bm), DllCall("DeleteDC", "ptr", o.dc)
}
Shrink(a, x, y, w1, h1, b) => DllCall("StretchBlt", "ptr", b.dc, "int", 0, "int", 0, "int", b.w, "int", b.h, "ptr", a.dc, "int", x, "int", y, "int", w1, "int", h1, "uint", 0xCC0020)
Copy(a, ax, ay, w1, h1, b, bx, by) => DllCall("BitBlt", "ptr", b.dc, "int", bx, "int", by, "int", w1, "int", h1, "ptr", a.dc, "int", ax, "int", ay, "uint", 0xCC0020)
Smooth(a, b) {   ; enlarge without blocky edges
    DllCall("SelectObject", "ptr", a.dc, "ptr", a.old)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "ptr", a.bm, "ptr", 0, "ptr*", &im := 0)
    DllCall("SelectObject", "ptr", a.dc, "ptr", a.bm)
    DllCall("gdiplus\GdipCreateFromHDC", "ptr", b.dc, "ptr*", &gr := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", gr, "int", 7), DllCall("gdiplus\GdipSetPixelOffsetMode", "ptr", gr, "int", 4)
    DllCall("gdiplus\GdipCreateImageAttributes", "ptr*", &at := 0), DllCall("gdiplus\GdipSetImageAttributesWrapMode", "ptr", at, "int", 3, "uint", 0, "int", 0)
    DllCall("gdiplus\GdipDrawImageRectRectI", "ptr", gr, "ptr", im, "int", 0, "int", 0, "int", b.w, "int", b.h, "int", 0, "int", 0, "int", a.w, "int", a.h, "int", 2, "ptr", at, "ptr", 0, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImageAttributes", "ptr", at), DllCall("gdiplus\GdipDeleteGraphics", "ptr", gr), DllCall("gdiplus\GdipDisposeImage", "ptr", im)
}
global rawPic := 0, glassAt := 0, lens := 0
GlassGrab(wp, lp, m, *) {   ; the dock says where its glass is: draw it now, then keep it up to date
    global glassAt
    if (!LensReady() && m = 0x5560)   ; without the lens only the picture taken before the dock slid up is right
        return (rawPic && SetTimer(GlassPaint.Bind(wp, lp), -1), 0)
    glassAt := [wp, lp]
    if !Look()
        return 0
    SetTimer(GlassPaint.Bind(wp, lp), -1)
    if LensReady()
        SetTimer(GlassTick, 120)
    return 0
}
GlassStop() => SetTimer(GlassTick, 0)
GlassTick() {   ; repaint only when something behind the glass has changed
    static old := ""
    if (isOpen || busy || !glassAt || !Look())
        return
    p := Canvas(96, 8), Shrink(rawPic, 0, 0, rawPic.w, rawPic.h, p)
    DllCall("SelectObject", "ptr", p.dc, "ptr", p.old)
    now := Buffer(96 * 8 * 4, 0), hd := Buffer(40, 0)
    NumPut("uint", 40, "int", 96, "int", -8, "ushort", 1, "ushort", 32, hd)
    DllCall("GetDIBits", "ptr", p.dc, "ptr", p.bm, "uint", 0, "uint", 8, "ptr", now, "ptr", hd, "uint", 0)
    Drop(p)
    if (old && DllCall("ntdll\RtlCompareMemory", "ptr", old, "ptr", now, "uptr", now.Size, "uptr") = now.Size)
        return
    old := now
    GlassPaint(glassAt*)
}
Look() {   ; copies the part of the screen behind the glass into rawPic
    global rawPic
    dock := WinExist("GlassDock.ini ahk_class RainmeterMeterWindow")
    if !dock
        return false
    WinGetPos(&x, &y, , , dock)
    x += glassAt[1] & 0xFFFF, y += glassAt[1] >> 16, w1 := glassAt[2] & 0xFFFF, h1 := glassAt[2] >> 16
    if (!rawPic || rawPic.w != w1 || rawPic.h != h1) {
        if rawPic
            Drop(rawPic)
        rawPic := Canvas(w1, h1)
    }
    if LensReady() {
        lens.got := false
        if (lens.dock != dock) {   ; Windows' magnifier can look at the screen as if one window were not there
            DllCall("magnification\MagSetWindowFilterList", "ptr", lens.eye, "uint", 0, "int", 1, "ptr*", dock)
            lens.dock := dock
        }
        rc := Buffer(16), NumPut("int", x, "int", y, "int", x + w1, "int", y + h1, rc)
        DllCall("SetWindowPos", "ptr", lens.eye, "ptr", 0, "int", 0, "int", 0, "int", w1, "int", h1, "uint", 0x14)
        DllCall("magnification\MagSetWindowSource", "ptr", lens.eye, "ptr", rc)
        return lens.got
    }
    sd := DllCall("GetDC", "ptr", 0, "ptr")
    DllCall("BitBlt", "ptr", rawPic.dc, "int", 0, "int", 0, "int", w1, "int", h1, "ptr", sd, "int", x, "int", y, "uint", 0xCC0020)
    DllCall("ReleaseDC", "ptr", 0, "ptr", sd)
    return true
}
LensReady() {
    global lens
    if IsObject(lens)
        return lens.ok
    lens := {ok: false, got: false, dock: 0, eye: 0}
    if (!DllCall("LoadLibrary", "str", "magnification.dll", "ptr") || !DllCall("magnification\MagInitialize"))
        return false
    lens.host := Gui("-Caption +ToolWindow +E0x80000 -DPIScale", "GlassLens")
    lens.eye := DllCall("CreateWindowEx", "uint", 0, "str", "Magnifier", "str", "", "uint", 0x50000000, "int", 0, "int", 0, "int", 0, "int", 0, "ptr", lens.host.Hwnd, "ptr", 0, "ptr", DllCall("GetModuleHandle", "ptr", 0, "ptr"), "ptr", 0, "ptr")
    lens.ok := lens.eye && DllCall("magnification\MagSetImageScalingCallback", "ptr", lens.eye, "ptr", CallbackCreate(LensPic, , 8))
    return lens.ok
}
LensPic(hw, src, info, dst, info2, r1, r2, dirty) {
    w1 := NumGet(info, 0, "uint"), h1 := NumGet(info, 4, "uint"), stride := NumGet(info, 24, "uint")
    hd := Buffer(40, 0), NumPut("uint", 40, "int", stride // 4, "int", -h1, "ushort", 1, "ushort", 32, hd)
    if rawPic
        lens.got := DllCall("SetDIBitsToDevice", "ptr", rawPic.dc, "int", 0, "int", 0, "uint", w1, "uint", h1, "int", 0, "int", 0, "uint", 0, "uint", h1, "ptr", src + NumGet(info, 28, "uint"), "ptr", hd, "uint", 0) != 0
    return 1
}
GlassPaint(wp, lp) {
    static no := 0
    if !rawPic
        return
    x := 0, y := 0, w1 := rawPic.w, h1 := rawPic.h, u := A_ScreenDPI / 96
    soft := IniRead(A_ScriptDir "\..\GlassDock.ini", "Variables", "Glass", 3) != 4
    out := soft ? Canvas(w1 // 3, h1 // 3) : Canvas(w1, h1)   ; a blur needs no detail, and small is quick
    if soft {
        a := Canvas(w1 // 6, h1 // 6), b := Canvas(w1 // 26, Max(4, h1 // 26)), c := Canvas(w1 // 6, h1 // 6)
        Shrink(rawPic, x, y, w1, h1, a), Shrink(a, 0, 0, a.w, a.h, b), Smooth(b, c), Smooth(c, out)
        Drop(a, b, c)
    } else {
        a := Canvas(w1 * 2 // 5, h1 * 2 // 5), t := Canvas(w1, h1)
        Shrink(rawPic, x, y, w1, h1, a), Smooth(a, t)
        Copy(t, 0, 0, w1, h1, out, 0, 0)
        band := Round(26 * u), push := 50 * u   ; near the rim, light comes from further inside
        loop band {
            i := A_Index - 1, s1 := Round((1 - i / band) ** 2 * push)
            Copy(t, 0, i + s1, w1, 1, out, 0, i), Copy(t, 0, h1 - 1 - i - s1, w1, 1, out, 0, h1 - 1 - i)
        }
        Copy(out, 0, 0, w1, h1, t, 0, 0)
        loop band {
            i := A_Index - 1, s1 := Round((1 - i / band) ** 2 * push)
            Copy(t, i + s1, 0, 1, h1, out, i, 0), Copy(t, w1 - 1 - i - s1, 0, 1, h1, out, w1 - 1 - i, 0)
        }
        dot := Canvas(1, 1), Shrink(out, 0, 0, w1, h1, dot)
        px := DllCall("GetPixel", "ptr", dot.dc, "int", 0, "int", 0, "uint")
        light := 0.299 * (px & 255) + 0.587 * (px >> 8 & 255) + 0.114 * (px >> 16 & 255)
        Bang('[!CommandMeasure mDock "Shade(' (light > 125 ? 1 : 0) ')" GlassDock]')
        Drop(a, t, dot)
    }
    no := !no, file := A_ScriptDir "\glass" no ".bmp"
    DllCall("SelectObject", "ptr", out.dc, "ptr", out.old)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "ptr", out.bm, "ptr", 0, "ptr*", &im := 0)
    id := Buffer(16), DllCall("ole32\CLSIDFromString", "str", "{557CF400-1A04-11D3-9A73-0000F81EF32E}", "ptr", id)
    DllCall("gdiplus\GdipSaveImageToFile", "ptr", im, "wstr", file, "ptr", id, "ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "ptr", im), Drop(out)
    Bang('[!SetOption GlassPic ImageName "' file '" GlassDock][!UpdateMeter GlassPic GlassDock][!Redraw GlassDock]')
}

; ---------- show desktop ----------
global peeking := false
DeskMsg(k) {   ; 1 pointer arrived, 2 pointer left, 3 clicked
    static clicked := false
    SetTimer(DeskPeek, 0)
    if (k = 1 && !clicked)
        return SetTimer(DeskPeek, -450)
    if (k = 2)
        clicked := false
    if peeking
        Glance(false)
    if (k = 3)
        clicked := true, ShowDesk()
}
ShowDesk() {   ; minimise everything; again puts it all back as it was
    static saved := []
    Track()
    up := [], using := false, down := []
    for w1 in UserWindows()
        try if (WinGetMinMax(w1.id) != -1) {
            up.Push(w1.id)
            if (w1.id = lastWin)
                using := true
        }
    for u in saved
        try if (WinGetMinMax(u) = -1)
            down.Push(u)
    if (down.Length && !using) {
        loop down.Length   ; back to front, so the last one used ends on top
            try WinRestore(down[down.Length - A_Index + 1])
        try WinActivate(down[1])
        saved := []
        return
    }
    for u in up
        try WinMinimize(u)
    saved := up
    Sleep 150
    try WinActivate("ahk_class Progman")   ; so nothing left behind counts as in use
}
DeskPeek() => Glance(true)
Glance(on) {   ; Windows' own peek: open windows turn to glass, nothing is minimised
    global peeking := on
    static fn := DllCall("GetProcAddress", "ptr", DllCall("LoadLibrary", "str", "dwmapi", "ptr"), "ptr", 113, "ptr")
    dock := WinExist("GlassDock.ini ahk_class RainmeterMeterWindow")
    if fn
        DllCall(fn, "int", on, "ptr", dock, "ptr", 0, "int", 1, "ptr", 0, "int")
}

; ---------- Bluetooth ----------
BlueTick() {   ; is it on, and what is connected
    static lib := DllCall("LoadLibrary", "str", "bthprops.cpl", "ptr")
    if (isOpen || busy)
        return
    k := 0, names := "", rp := Buffer(4, 0), radio := 0
    NumPut("uint", 4, rp)
    f := DllCall("bthprops.cpl\BluetoothFindFirstRadio", "ptr", rp, "ptr*", &radio, "ptr")
    if f {
        k := 1
        sp := Buffer(40, 0), di := Buffer(560, 0)
        NumPut("uint", 40, "int", 1, "int", 1, "int", 0, "int", 1, sp), NumPut("ptr", radio, sp, 32), NumPut("uint", 560, di)
        h2 := DllCall("bthprops.cpl\BluetoothFindFirstDevice", "ptr", sp, "ptr", di, "ptr")
        more := h2
        while more {
            nm := RegExReplace(StrGet(di.Ptr + 64, 248, "UTF-16"), '["#%\[\]]')
            if (NumGet(di, 20, "int") && !InStr(names, nm))
                k := 2, names .= (names = "" ? "" : ", ") nm
            more := DllCall("bthprops.cpl\BluetoothFindNextDevice", "ptr", h2, "ptr", di)
        }
        if h2
            DllCall("bthprops.cpl\BluetoothFindDeviceClose", "ptr", h2)
        DllCall("CloseHandle", "ptr", radio), DllCall("bthprops.cpl\BluetoothFindRadioClose", "ptr", f)
    }
    Bang('[!SetVariable Blue "' (k = 0 ? "Bluetooth is off" : k = 1 ? "Bluetooth: nothing connected" : names " connected") '" GlassDock]')
    Bang('[!CommandMeasure mDock "Blue(' k ')" GlassDock]')
}

; ---------- right-click menus ----------
Term() => FileExist(EnvGet("LOCALAPPDATA") "\Microsoft\WindowsApps\wt.exe") ? "wt.exe" : "powershell.exe"
Go(what) {
    try {
        switch what {
            case "terminal": Run(Term())
            case "admin": Run("*RunAs " Term())
            case "run": ComObject("Shell.Application").FileRun()
            case "grid": Toggle()
            case "pick": OpenPick()
            case "desktop": ShowDesk()
            case "clip": Send("#v")
            case "tray": TrayPalette()
            case "back": BackMenu()
            case "lock": DllCall("LockWorkStation")
            case "sleep": DllCall("PowrProf\SetSuspendState", "int", 0, "int", 0, "int", 0)
            case "out": Ask("Sign out", 0)
            case "restart": Ask("Restart", 2)
            case "off": Ask("Shut down", 1)
            default: Run(what)
        }
    }
}
Ask(word, code) {
    if (MsgBox(word " now? Save your work first.", word, "YesNo Icon! Default2 262144") = "Yes")
        Shutdown(code)
}
FillMenu(m, items) {
    for it in items {
        if !(it is Array)
            m.Add()
        else if (it[2] is Menu)
            m.Add(it[1], it[2])
        else
            m.Add(it[1], ((what, *) => SetTimer(Go.Bind(what), -1)).Bind(it[2]))
    }
    return m
}
ShowAbove(m) {   ; sits just above the dock, which otherwise covers its own menu
    CoordMode("Mouse", "Screen")
    MouseGetPos(&x, &y)
    lift := 160 * A_ScreenDPI // 96
    if (y < A_ScreenHeight - lift)   ; opened from the keyboard: middle of the screen
        x := A_ScreenWidth // 2
    DllCall("SetForegroundWindow", "ptr", A_ScriptHwnd)
    DllCall("TrackPopupMenuEx", "ptr", m.Handle, "uint", 0x24, "int", x, "int", A_ScreenHeight - lift, "ptr", A_ScriptHwnd, "ptr", 0)
    PostMessage(0, 0, 0, , A_ScriptHwnd)
    Sleep 50   ; let the chosen item run before the menu object goes away
}
QuickMenu() {
    tools := FillMenu(Menu(), [["Device Manager", "devmgmt.msc"], ["Disk Management", "diskmgmt.msc"], ["Network Connections", "ncpa.cpl"], ["Event Viewer", "eventvwr.msc"], ["Computer Management", "compmgmt.msc"], ["Services", "services.msc"], ["Mobility Centre", "mblctr.exe"]])
    pow := FillMenu(Menu(), [["Lock", "lock"], ["Sleep", "sleep"], ["Sign out", "out"], 0, ["Restart", "restart"], ["Shut down", "off"]])
    m := FillMenu(Menu(), [["Terminal", "terminal"], ["Terminal (Admin)", "admin"], ["Task Manager", "taskmgr.exe"], ["Settings", "ms-settings:"], ["File Explorer", "explorer.exe"], ["Search my apps", "grid"], ["Add or remove dock apps", "pick"], ["Run...", "run"], 0,
        ["Installed apps", "ms-settings:appsfeatures"], ["Power && battery", "ms-settings:powersleep"], ["System info", "ms-settings:about"], ["Bluetooth", "ms-settings:bluetooth"], ["Admin tools", tools], 0,
        ["Take a screenshot", "ms-screenclip:"], ["Clipboard history", "clip"], ["Background apps (tray icons)", "tray"], ["Scripts and USB", "back"], ["Show desktop", "desktop"], 0,
        ["Shut down or sign out", pow]])
    ShowAbove(m)
}
PeekBar() {
    global peekTo := A_TickCount + 15000
    SetBar(false)
    try WinActivate("ahk_class Shell_TrayWnd")
}
; Windows' own hidden-icons palette, opened above the dock with the taskbar kept invisible
global FLY := "ahk_class TopLevelWindowForOverflowXamlIsland"
FlyOpen() {
    u := WinExist(FLY)
    return u && DllCall("IsWindowVisible", "ptr", u) ? u : 0
}
TrayPalette() {
    global peekTo
    static last := 0
    if (FlyOpen() || A_TickCount - last < 400)
        return
    bar := WinExist("ahk_class Shell_TrayWnd")
    CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
    peekTo := A_TickCount + 600000
    try WinSetTransparent(1, bar)
    WinShow(bar)
    try WinActivate(bar)
    Sleep 200
    Send("#b")
    Sleep 200
    Send("{Enter}")
    u := 0
    loop 30 {
        Sleep 50
        if (u := FlyOpen())
            break
    }
    if !u {   ; could not open it: fall back to showing the whole taskbar for a while
        try WinSetTransparent("Off", bar)
        return PeekBar()
    }
    Sleep 150
    try {
        WinGetPos(, , &w1, &h1, u)
        lift := 125 * A_ScreenDPI // 96
        if (my < A_ScreenHeight - lift)
            mx := A_ScreenWidth // 2
        WinMove(Max(8, Min(A_ScreenWidth - w1 - 8, mx - w1 // 2)), A_ScreenHeight - lift - h1, , , u)
    }
    while FlyOpen()
        Sleep 150
    last := A_TickCount, peekTo := 0
    SetBar(barHidden)
    try WinSetTransparent("Off", bar)
}
UsbDrives() {
    out := []
    loop parse DriveGetList() {
        dl := A_LoopField ":"
        if (dl = EnvGet("SystemDrive"))
            continue
        usb := DriveGetType(dl "\") = "Removable"
        fh := DllCall("CreateFile", "str", "\\.\" dl, "uint", 0, "uint", 3, "ptr", 0, "uint", 3, "uint", 0, "ptr", 0, "ptr")
        if (fh != -1) {
            qy := Buffer(12, 0), rs := Buffer(1024, 0)
            if DllCall("DeviceIoControl", "ptr", fh, "uint", 0x2D1400, "ptr", qy, "uint", 12, "ptr", rs, "uint", 1024, "uint*", 0, "ptr", 0)
                usb := NumGet(rs, 28, "uint") = 7
            DllCall("CloseHandle", "ptr", fh)
        }
        if !usb
            continue
        try if (DriveGetStatus(dl "\") = "Ready")
            out.Push([dl, DriveGetLabel(dl "\")])
    }
    return out
}
Eject(dl) {
    ComObject("Shell.Application").NameSpace(17).ParseName(dl "\").InvokeVerb("Eject")
    Sleep 2500
    ok := true
    try ok := DriveGetStatus(dl "\") != "Ready"
    TrayTip(ok ? "You can unplug it now." : "Something is still using it. Close open files and try again.", ok ? dl " ejected" : dl " is busy")
}
BackMenu() {   ; running AutoHotkey scripts, USB drives
    m := Menu()
    m.Add("RUNNING SCRIPTS", (*) => 0), m.Disable("RUNNING SCRIPTS")
    for u in WinGetList("ahk_class AutoHotkey") {
        f := RegExReplace(WinGetTitle(u), " - AutoHotkey.*$")
        if !InStr(f, "\")
            continue
        SplitPath(f, &nm, &dr)
        sm := Menu(), mine := u = A_ScriptHwnd
        sm.Add("Open its folder", ((p, *) => Run('explorer.exe /select,"' p '"')).Bind(f))
        sm.Add("Restart it", ((w, *) => PostMessage(0x111, 65303, 0, , w)).Bind(u))
        if !mine {
            sm.Add("Pause / resume", ((w, *) => PostMessage(0x111, 65306, 0, , w)).Bind(u))
            sm.Add("Stop it", ((w, *) => PostMessage(0x111, 65307, 0, , w)).Bind(u))
        }
        m.Add(nm (mine ? "  (this dock)" : ""), sm)
    }
    m.Add()
    m.Add("USB DRIVES", (*) => 0), m.Disable("USB DRIVES")
    dv := UsbDrives()
    if !dv.Length
        m.Add("None plugged in", (*) => 0), m.Disable("None plugged in")
    for x in dv
        m.Add("Eject " (x[2] != "" ? StrReplace(x[2], "&", "&&") " " : "") "(" x[1] ")", ((q, *) => SetTimer(Eject.Bind(q), -1)).Bind(x[1]))
    m.Add("Other devices to remove...", (*) => Run("rundll32.exe shell32.dll,Control_RunDLL hotplug.dll"))
    m.Add()
    m.Add("Background apps (tray icons)", (*) => SetTimer(TrayPalette, -1))
    m.Add("Choose what starts with Windows", (*) => Run("ms-settings:startupapps"))
    ShowAbove(m)
}
AppName(f) {
    SplitPath(f, , , , &b)
    return RegExReplace(b, "^\d+\s+")
}
DockMenu(i) {
    if (i < 1 || i > slots.Length)
        return
    sl := slots[i], wins := Match(sl, UserWindows()), m := Menu(), nm := AppName(sl.path)
    for u in wins
        try m.Add((wins.Length > 1 ? A_Index ".  " : "") StrReplace(SubStr(WinGetTitle(u), 1, 48), "&", "&&"), ((id, *) => WinActivate(id)).Bind(u))
    if wins.Length
        m.Add()
    m.Add(wins.Length ? "Open another" : "Open " StrReplace(nm, "&", "&&"), (*) => Run('"' sl.path '"'))
    if wins.Length
        m.Add(wins.Length > 1 ? "Close all " wins.Length " windows" : "Close window", (*) => CloseAll(wins))
    m.Add()
    if (i > 1)
        m.Add("Move left", (*) => Move(i, -1))
    if (i < slots.Length)
        m.Add("Move right", (*) => Move(i, 1))
    m.Add("Unpin from dock", (*) => Unpin(sl.path))
    m.Add("Add more apps...", (*) => SetTimer(OpenPick, -1))
    ds := Menu()
    ds.Add("Auto-hide on / off", (*) => Flick("AutoHide"))
    now := IniRead(A_ScriptDir "\..\GlassDock.ini", "Variables", "Glass", 3)
    for k, t in ["Glass: clear", "Glass: frosted light", "Glass: frosted dark", "Glass: liquid"] {
        ds.Add(t, ((v, *) => SetGlass(v)).Bind(k))
        if (k = now)
            ds.Check(t)
    }
    ds.Add("Open the Apps folder", (*) => Run(APPDIR))
    m.Add("Dock settings", ds)
    ShowAbove(m)
}
CloseAll(wins) {
    for u in wins
        try WinClose(u)
}
Flick(k) {
    f := A_ScriptDir "\..\GlassDock.ini"
    IniWrite(1 - IniRead(f, "Variables", k), f, "Variables", k)
    DockRefresh()
}
DockRefresh() {
    LoadSlots()
    Bang('[!Refresh GlassDock]')
}
Paths() {
    LoadSlots(), o := []
    for sl in slots
        o.Push(sl.path)
    return o
}
Renumber(list) {   ; file names carry the order: "03 Brave.lnk"
    tmp := []
    for f in list {
        SplitPath(f, , , &x)
        t := APPDIR "\~" A_Index "." x, n := AppName(f)
        FileMove(f, t, 1), tmp.Push([t, APPDIR "\" Format("{:02}", A_Index) " " n "." x])
    }
    for t in tmp
        FileMove(t[1], t[2], 1)
}
Move(i, d) {
    l := Paths(), t := l.RemoveAt(i), l.InsertAt(i + d, t)
    Renumber(l), DockRefresh()
}
Unpin(f) {
    try FileRecycle(f)
    Renumber(Paths()), DockRefresh()
}
Pin(a) {
    MakeLnk(a.id, APPDIR "\" Format("{:02}", Paths().Length + 1) " " Clean(a.name) ".lnk")
    DockRefresh()
}
Clean(nm) => RegExReplace(nm, '[\\/:*?"<>|]')
Pinned(nm) {
    nm := Clean(nm)
    for sl in slots
        if (AppName(sl.path) = nm)
            return sl.path
    return ""
}
AddFiles(files) {   ; shortcuts, programs, folders or documents dropped on the dock
    n := Paths().Length, added := 0
    for f in files {
        if (n >= 40)
            break
        SplitPath(f, &full, , &x, &b)
        dir := InStr(FileExist(f), "D"), link := !dir && x ~= "i)^(lnk|url)$"
        b := RegExReplace(RegExReplace(dir ? full : b, "i) - Shortcut( \(\d+\))?$"), "^\d+\s+")
        if (b = "" || Pinned(b))
            continue
        to := APPDIR "\" Format("{:02}", n + 1) " " b "." (link ? x : "lnk")
        try {
            link ? FileCopy(f, to) : FileCreateShortcut(f, to)
            n += 1, added += 1
        }
    }
    if added
        DockRefresh()
}
DragTick() {   ; something is being dragged near the bottom of the screen: offer the dock as a place to drop it
    static g1 := 0, ends := 0, on := false
    u := WinExist("ahk_class SysDragImage")
    drag := u && DllCall("IsWindowVisible", "ptr", u) && GetKeyState("LButton", "P")
    if (!drag && !on)
        return
    CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
    z := A_ScreenDPI / 96, w1 := Round(560 * z), h1 := Round(84 * z)
    if (drag && mx >= 0 && mx < W && my > H - 200 * z && my <= H) {
        if !g1 {
            g1 := Gui("-Caption +AlwaysOnTop +ToolWindow +E0x08000000 -DPIScale", "GlassDrop")
            g1.BackColor := "1C1E26", g1.SetFont("s14 cWhite w700", "Segoe UI")
            g1.Add("Text", "x0 y0 w" w1 " h" h1 " Center 0x200", "+   Drop here to add it to the dock")
            g1.OnEvent("DropFiles", (gg, cc, files, *) => AddFiles(files))
        }
        ends := A_TickCount + 700
        if !on {
            on := true
            g1.Show("NA x" (W - w1) // 2 " y" H - h1 - Round(16 * z) " w" w1 " h" h1)
            WinSetTransparent(240, g1), WinSetRegion("0-0 w" w1 " h" h1 " r" Round(44 * z) "-" Round(44 * z), g1)
        }
    } else if (drag || A_TickCount > ends)   ; a moment's grace, so the drop itself can arrive
        g1.Hide(), on := false
}
OnRight(wp, lp, m, hw) {
    if (hw != win.Hwnd || !isOpen || busy)
        return
    i := Hit(lp)
    if (i > 0 && i < 1000)
        SetTimer(GridMenu.Bind(view[i]), -1)
}
GridMenu(a) {
    m := Menu(), f := Pinned(a.name)
    m.Add("Open", (*) => (CloseGrid(), Run('explorer.exe "shell:AppsFolder\' a.id '"')))
    if f
        m.Add("Unpin from dock", (*) => Unpin(f))
    else if (slots.Length < 40)
        m.Add("Pin to dock", (*) => Pin(a))
    m.Show()
}

; ---------- real Windows shortcuts for any app, Store apps included ----------
MakeLnk(id, file) {
    if DllCall("shell32\SHParseDisplayName", "str", "shell:AppsFolder\" id, "ptr", 0, "ptr*", &pidl := 0, "uint", 0, "ptr", 0)
        return false
    lk := ComObject("{00021401-0000-0000-C000-000000000046}", "{000214F9-0000-0000-C000-000000000046}")
    ComCall(5, lk, "ptr", pidl)
    ComCall(6, ComObjQuery(lk, "{0000010B-0000-0000-C000-000000000046}"), "str", file, "int", 1)
    DllCall("ole32\CoTaskMemFree", "ptr", pidl)
    return true
}
LnkId(file) {
    o := ""
    try {
        lk := ComObject("{00021401-0000-0000-C000-000000000046}", "{000214F9-0000-0000-C000-000000000046}")
        ComCall(5, ComObjQuery(lk, "{0000010B-0000-0000-C000-000000000046}"), "str", file, "int", 0)
        ComCall(4, lk, "ptr*", &pidl := 0)
        if !DllCall("shell32\SHGetNameFromIDList", "ptr", pidl, "uint", 0x80028000, "ptr*", &ps := 0) {
            o := StrGet(ps, "UTF-16")
            DllCall("ole32\CoTaskMemFree", "ptr", ps)
        }
        DllCall("ole32\CoTaskMemFree", "ptr", pidl)
    }
    return InStr(o, "4234D49B") ? RegExReplace(o, "^.*?\}\\") : ""
}
ImportPins() {   ; once: copy what was pinned on the Windows taskbar, in the same order
    DirCreate(APPDIR)
    log := "", list := [], have := Map(), byId := Map(), hex := ""
    try hex := RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband", "Favorites")
    txt := ["", ""]
    loop 2 {
        o := A_Index, p := (o - 1) * 2 + 1, t := ""
        while (p + 3 <= StrLen(hex)) {
            c := Integer("0x" SubStr(hex, p + 2, 2) SubStr(hex, p, 2))
            t .= c >= 32 && c < 0xD800 ? Chr(c) : "`n", p += 4
        }
        txt[o] := t
    }
    for a in apps
        byId[StrLower(a.id)] := a
    for f in Paths()
        have[StrLower(AppName(f))] := f
    found := []
    for t in txt {
        at := 1
        while (at := RegExMatch(t, '[\w.\-]+_[a-z0-9]{13}!\w[\w.\-]*|[^\n\\/:*?"<>|]{1,60}\.lnk', &m, at))
            found.Push([at, m[0]]), at += StrLen(m[0])
    }
    loop found.Length   ; into taskbar order
        loop found.Length - A_Index
            if (found[A_Index][1] > found[A_Index + 1][1])
                x := found[A_Index], found[A_Index] := found[A_Index + 1], found[A_Index + 1] := x
    used := Map(), src := A_AppData "\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\"
    for it in found {
        v := it[2], file := "", nm := "?"
        if RegExMatch(v, "i)\.lnk$") {
            nm := SubStr(v, 1, -4)
            if have.Has(StrLower(nm))
                file := have[StrLower(nm)]
            else if (FileExist(src v) && !used.Has(StrLower(nm)))
                file := APPDIR "\90 " v, FileCopy(src v, file, 1)
        } else if byId.Has(StrLower(v)) {
            nm := RegExReplace(byId[StrLower(v)].name, '[\\/:*?"<>|]')
            if have.Has(StrLower(nm))
                file := have[StrLower(nm)]
            else if (!used.Has(StrLower(nm)) && MakeLnk(v, APPDIR "\91 " nm ".lnk"))
                file := APPDIR "\91 " nm ".lnk"
        }
        log .= v " -> " nm "`n"
        if (file != "" && !used.Has(StrLower(nm)) && list.Length < 40)
            used[StrLower(nm)] := 1, list.Push(file)
    }
    for k, f in have
        if (!used.Has(k) && list.Length < 40)
            list.Push(f)
    if list.Length
        Renumber(list)
    else
        Starter()
    FileAppend("Taskbar pins found (this file stops them being imported again)`n" log, A_ScriptDir "\pins.txt", "UTF-8")
    DockRefresh()
}

Bang(t) {
    static cds := Buffer(24, 0)
    w1 := DllCall("FindWindow", "str", "DummyRainWClass", "ptr", 0, "ptr")
    if !w1
        w1 := DllCall("FindWindow", "str", "RainmeterTrayClass", "ptr", 0, "ptr")
    if !w1
        return
    b := Buffer(StrPut(t, "UTF-16")), StrPut(t, b, "UTF-16")
    NumPut("ptr", 1, cds, 0), NumPut("uint", b.Size, cds, 8), NumPut("ptr", b.Ptr, cds, 16)
    DllCall("SendMessageTimeout", "ptr", w1, "uint", 0x4A, "ptr", 0, "ptr", cds, "uint", 2, "uint", 500, "ptr*", 0)
}
DoButton(i) {
    what := BTN[i][2]
    CloseGrid()
    SetTimer(Go.Bind(what), -1)
}

; ---------- input ----------
OnChar(h, c) {
    global query
    loop parse c
        if (Ord(A_LoopField) >= 32 && StrLen(query) < 40)
            query .= A_LoopField
    Filter(), Draw()
}
OnKey(h, vk, sc) {
    global query, sel, page
    per := COLS * ROWS, n := view.Length
    if (sel < 0 || sel > n)
        sel := 0
    switch GetKeyName(Format("vk{:x}sc{:x}", vk, sc)) {
        case "Escape":
            if (query = "")
                return SetTimer(CloseGrid, -1)
            query := "", Filter()
        case "Backspace": query := SubStr(query, 1, -1), Filter()
        case "Enter", "NumpadEnter": return SetTimer(Launch.Bind(sel), -1)
        case "Tab": sel := Min(n, sel + 1)
        case "Right":
            if (query = "")
                return SetTimer(Flip.Bind(1), -1)
            sel := Min(n, sel + 1)
        case "Left":
            if (query = "")
                return SetTimer(Flip.Bind(-1), -1)
            sel := Max(1, sel - 1)
        case "Down": sel := sel ? Min(n, sel + COLS) : Min(n, page * per + 1)
        case "Up": sel := Max(1, sel - COLS)
        case "PgDn": return SetTimer(Flip.Bind(1), -1)
        case "PgUp": return SetTimer(Flip.Bind(-1), -1)
    }
    if (sel > 0)
        page := (sel - 1) // per
    Draw()
}
Pages() => (Max(1, view.Length) - 1) // (COLS * ROWS) + 1
Flip(d) {
    global page, sel, busy
    np := Max(0, Min(Pages() - 1, page + d))
    if (busy || !isOpen || np = page)
        return
    busy := true, sel := 0, dir := np > page ? 1 : -1
    st := A_TickCount
    while ((e := (A_TickCount - st) / 240) < 1) {
        Draw(255, np, dir, 1 - (1 - e) ** 3)
        Sleep 1
    }
    page := np
    Draw()
    busy := false
}
Hit(l) {
    ; 1.. app   1001.. card   -1.. button   5001/5002 arrows   6000.. page dot   7000 font   9999 search bar
    x := l & 0xFFFF, y := (l >> 16) & 0xFFFF
    r := FontRect()
    if (x >= r[1] && x < r[1] + r[3] && y >= r[2] && y < r[2] + r[4])
        return 7000
    loop picking ? 0 : BTN.Length {
        r := BtnRect(A_Index)
        if (x >= r[1] && x < r[1] + r[3] && y >= r[2] && y < r[2] + r[4])
            return -A_Index
    }
    n := CardList().Length
    loop n {
        r := CardRect(A_Index, n)
        if (x >= r[1] && x < r[1] + r[3] && y >= r[2] && y < r[2] + r[4])
            return 1000 + A_Index
    }
    if (y > 85 * K && y < 165 * K && Abs(x - W / 2) < 290 * K)
        return 9999
    if (y >= GY && y < GY + ROWS * CH) {   ; the whole strip beside the apps works, not just the arrow
        if (x < GX - 20 * K && page > 0)
            return 5001
        if (x >= GX + COLS * CW + 20 * K && page < Pages() - 1)
            return 5002
    }
    if (Abs(y - DotY()) < 20 * K && Pages() > 1) {
        p := Floor((x - W / 2) / (34 * K) + Pages() / 2)
        if (p >= 0 && p < Pages())
            return 6000 + p
    }
    if (x < GX || y < GY || x >= GX + COLS * CW || y >= GY + ROWS * CH)
        return 0
    i := page * COLS * ROWS + ((y - GY) // CH) * COLS + (x - GX) // CW + 1
    return i <= view.Length ? i : 0
}
DotY() => GY + ROWS * CH + 28 * K
OnDown(wp, lp, m, hw) {
    global downX
    if (hw = win.Hwnd)
        downX := lp & 0xFFFF
}
OnClick(wp, lp, m, hw) {
    if (hw != win.Hwnd || !isOpen || busy)
        return
    dx := (lp & 0xFFFF) - downX
    if (Abs(dx) > 70 * K)   ; dragged: swipe to the next page
        return (SetTimer(Flip.Bind(dx < 0 ? 1 : -1), -1), 0)
    i := Hit(lp)
    if (i = 9999)
        return
    if (i = 7000)
        SetTimer(NextFont, -1)
    else if (i >= 6000)
        SetTimer(Flip.Bind(i - 6000 - page), -1)
    else if (i >= 5001)
        SetTimer(Flip.Bind(i = 5001 ? -1 : 1), -1)
    else if (i > 1000)
        SetTimer(DoCard.Bind(i - 1000), -1)
    else if (i > 0)
        SetTimer(Launch.Bind(i), -1)
    else if (i < 0)
        SetTimer(DoButton.Bind(-i), -1)
    else
        SetTimer(CloseGrid, -1)
}
OnMove(wp, lp, m, hw) {
    global sel
    static last := 0
    if (hw != win.Hwnd || !isOpen || busy || lp = last)
        return
    last := lp, i := Hit(lp)
    if (i != sel && i != 0 && i != 9999)
        sel := i, Draw()
}
OnWheel(wp, lp, m, hw) {
    if (hw = win.Hwnd)
        Wheel(-Signed(wp))
}
OnHWheel(wp, lp, m, hw) {
    if (hw = win.Hwnd)
        Wheel(Signed(wp))
}
Signed(wp) {
    v := (wp >> 16) & 0xFFFF
    return v > 0x7FFF ? v - 0x10000 : v
}
Wheel(v) {   ; adds up small touchpad steps; one swipe = one page
    static sum := 0, at := 0, flipped := 0
    now := A_TickCount
    if (now - at > 250 || sum * v < 0)
        sum := 0
    at := now
    if (now - flipped < 420)
        return
    sum += v
    if (Abs(sum) >= 80)
        SetTimer(Flip.Bind(sum > 0 ? 1 : -1), -1), sum := 0, flipped := now
}
OnActivate(wp, lp, m, hw) {
    if (hw = win.Hwnd && isOpen && !(wp & 0xFFFF))
        SetTimer(CloseGrid, -1)
}

; ---------- drawing ----------
MakeBack() {
    ; frosted glass: shrink the live screen, then stretch it back smoothly under a tint
    sw := W // 20, sh := H // 20
    sdc := DllCall("GetDC", "ptr", 0, "ptr"), c := DllCall("CreateCompatibleDC", "ptr", sdc, "ptr")
    b := DllCall("CreateCompatibleBitmap", "ptr", sdc, "int", sw, "int", sh, "ptr")
    o := DllCall("SelectObject", "ptr", c, "ptr", b, "ptr")
    DllCall("SetStretchBltMode", "ptr", c, "int", 4)
    DllCall("StretchBlt", "ptr", c, "int", 0, "int", 0, "int", sw, "int", sh, "ptr", sdc, "int", 0, "int", 0, "int", W, "int", H, "uint", 0xCC0020)
    DllCall("SelectObject", "ptr", c, "ptr", o)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "ptr", b, "ptr", 0, "ptr*", &s := 0)
    DllCall("gdiplus\GdipCreateFromHDC", "ptr", bdc, "ptr*", &g2 := 0)
    DllCall("gdiplus\GdipSetInterpolationMode", "ptr", g2, "int", 7)
    m := Round(W / sw * 1.5)
    DllCall("gdiplus\GdipDrawImageRectI", "ptr", g2, "ptr", s, "int", -m, "int", -m, "int", W + 2 * m, "int", H + 2 * m)
    Fill(g2, 0x78101218, 0, 0, W, H)
    DllCall("gdiplus\GdipFlush", "ptr", g2, "int", 1)
    DllCall("gdiplus\GdipDeleteGraphics", "ptr", g2)
    DllCall("gdiplus\GdipDisposeImage", "ptr", s)
    DllCall("DeleteObject", "ptr", b), DllCall("DeleteDC", "ptr", c), DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
}
Fill(gr, col, x, y, w, h) {
    DllCall("gdiplus\GdipCreateSolidFill", "uint", col, "ptr*", &br := 0)
    DllCall("gdiplus\GdipFillRectangle", "ptr", gr, "ptr", br, "float", x, "float", y, "float", w, "float", h)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
Round4(col, line, x, y, w, h, r) {
    d := 2 * r
    DllCall("gdiplus\GdipCreatePath", "int", 0, "ptr*", &p := 0)
    for q in [[x, y, 180], [x + w - d, y, 270], [x + w - d, y + h - d, 0], [x, y + h - d, 90]]
        DllCall("gdiplus\GdipAddPathArc", "ptr", p, "float", q[1], "float", q[2], "float", d, "float", d, "float", q[3], "float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "ptr", p)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", col, "ptr*", &br := 0)
    DllCall("gdiplus\GdipFillPath", "ptr", G, "ptr", br, "ptr", p)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
    if line {
        DllCall("gdiplus\GdipCreatePen1", "uint", line, "float", 1.2, "int", 2, "ptr*", &pn := 0)
        DllCall("gdiplus\GdipDrawPath", "ptr", G, "ptr", pn, "ptr", p)
        DllCall("gdiplus\GdipDeletePen", "ptr", pn)
    }
    DllCall("gdiplus\GdipDeletePath", "ptr", p)
}
Text(s, font, col, x, y, w, h) {
    rc := Buffer(16)
    NumPut("float", x, "float", y, "float", w, "float", h, rc)
    DllCall("gdiplus\GdipCreateSolidFill", "uint", col, "ptr*", &br := 0)
    DllCall("gdiplus\GdipDrawString", "ptr", G, "wstr", s, "int", -1, "ptr", font, "ptr", rc, "ptr", fmt, "ptr", br)
    DllCall("gdiplus\GdipDeleteBrush", "ptr", br)
}
BtnRect(i) {
    bw := 128 * K, gap := 12 * K, tot := BTN.Length * bw + (BTN.Length - 1) * gap
    return [(W - tot) / 2 + (i - 1) * (bw + gap), 984 * K, bw, 42 * K]
}
Items(pg, dx) {
    per := COLS * ROWS
    loop per {
        i := pg * per + A_Index
        if (i > view.Length)
            break
        a := view[i], cx := GX + Mod(A_Index - 1, COLS) * CW + Round(dx), cy := GY + ((A_Index - 1) // COLS) * CH
        if (cx + CW < 0 || cx > W)
            continue
        if (i = sel)
            Round4(0x33FFFFFF, 0x40FFFFFF, cx + 14 * K, cy + 4 * K, CW - 28 * K, CH - 8 * K, 20 * K)
        if a.bmp
            DllCall("gdiplus\GdipDrawImageRectI", "ptr", G, "ptr", a.bmp, "int", cx + (CW - a.sz) // 2, "int", cy + Round(16 * K) + (IC - a.sz) // 2, "int", a.sz, "int", a.sz)
        else
            Round4(0x28FFFFFF, 0, cx + (CW - IC) / 2, cy + 16 * K, IC, IC, 18 * K)
        if picking
            Badge(cx + (CW + IC) / 2 - 4 * K, cy + 22 * K, Pinned(a.name) != "")
        Text(a.name, fSmall, 0xF5FFFFFF, cx + 18 * K, cy + 16 * K + IC + 6 * K, CW - 36 * K, 28 * K)
    }
}
Badge(x, y, on) {   ; green tick = on the dock, plus = not yet
    r := 15 * K
    Round4(on ? 0xFF2FB457 : 0xD8262A34, 0xB0FFFFFF, x - r, y - r, 2 * r, 2 * r, r)
    DllCall("gdiplus\GdipCreatePen1", "uint", 0xFFFFFFFF, "float", 2.8 * K, "int", 2, "ptr*", &pn := 0)
    for q in on ? [[-6, 0, -1.5, 5], [-1.5, 5, 6.5, -5]] : [[-6, 0, 6, 0], [0, -6, 0, 6]]
        DllCall("gdiplus\GdipDrawLine", "ptr", G, "ptr", pn, "float", x + q[1] * K, "float", y + q[2] * K, "float", x + q[3] * K, "float", y + q[4] * K)
    DllCall("gdiplus\GdipDeletePen", "ptr", pn)
}
Arrow(right) {
    ax := right ? W - 118 * K : 118 * K, ay := GY + ROWS * CH / 2, rr := 34 * K, dd := (right ? 7 : -7) * K
    Round4(sel = (right ? 5002 : 5001) ? 0x60FFFFFF : 0x2CFFFFFF, 0x50FFFFFF, ax - rr, ay - rr, 2 * rr, 2 * rr, rr)
    DllCall("gdiplus\GdipCreatePen1", "uint", 0xF0FFFFFF, "float", 3.4 * K, "int", 2, "ptr*", &pn := 0)
    DllCall("gdiplus\GdipDrawLine", "ptr", G, "ptr", pn, "float", ax - dd, "float", ay - 13 * K, "float", ax + dd, "float", ay)
    DllCall("gdiplus\GdipDrawLine", "ptr", G, "ptr", pn, "float", ax + dd, "float", ay, "float", ax - dd, "float", ay + 13 * K)
    DllCall("gdiplus\GdipDeletePen", "ptr", pn)
}
Draw(alpha := 255, np := -1, dir := 0, t := 0) {
    was := Critical("On")   ; never let a key press interrupt a half-drawn frame
    DllCall("gdiplus\GdipFlush", "ptr", G, "int", 1)
    DllCall("BitBlt", "ptr", mdc, "int", 0, "int", 0, "int", W, "int", H, "ptr", bdc, "int", 0, "int", 0, "uint", 0xCC0020)
    sw := 520 * K, sx := (W - sw) / 2, sy := 98 * K
    Round4(0x30FFFFFF, 0x50FFFFFF, sx, sy, sw, 52 * K, 26 * K)
    Text(query = "" ? "Type to search" : query "|", fBig, query = "" ? 0xA0FFFFFF : 0xFFFFFFFF, sx + 20 * K, sy, sw - 40 * K, 52 * K)
    r := FontRect()
    Round4(sel = 7000 ? 0x50FFFFFF : 0x26FFFFFF, 0x40FFFFFF, r[1], r[2], r[3], r[4], 26 * K)
    Text("Aa  " FONTS[fontNo][1], fSmall, 0xF0FFFFFF, r[1], r[2], r[3], r[4])
    if picking
        Text("Click an app to add it to the dock. Click it again to take it off.", fBig, 0xFFFFFFFF, 0, 40 * K, W, 44 * K)
    cl := CardList(), n := cl.Length
    for i, c in cl {
        r := CardRect(i, n), pad := 14 * K
        Round4(sel = 1000 + i ? 0x55FFFFFF : 0x22FFFFFF, 0x3CFFFFFF, r[1], r[2], r[3], r[4], 14 * K)
        if c.bmp {
            DllCall("gdiplus\GdipDrawImageRectI", "ptr", G, "ptr", c.bmp, "int", Round(r[1] + 11 * K), "int", Round(r[2] + 11 * K), "int", Round(24 * K), "int", Round(24 * K))
            pad := 42 * K
        }
        Text(c.title, fSmall, 0xF0FFFFFF, r[1] + pad, r[2], r[3] - pad - 12 * K, r[4])
    }
    if (np < 0)
        Items(page, 0)
    else
        Items(page, -dir * t * W), Items(np, dir * (1 - t) * W)
    if !view.Length
        Text(!apps.Length ? "Loading your apps..." : "No app matches that. Press Enter to search the web.", fBig, 0xC0FFFFFF, 0, GY, W, 200 * K)
    cur := np < 0 ? page : np, pc := Pages()
    if (cur > 0)
        Arrow(false)
    if (cur < pc - 1)
        Arrow(true)
    if (pc > 1)
        loop pc {
            r := (A_Index - 1 = cur ? 7 : sel = 5999 + A_Index ? 7 : 5) * K
            Round4(A_Index - 1 = cur ? 0xFFFFFFFF : 0x70FFFFFF, 0, W / 2 + (A_Index - (pc + 1) / 2) * 34 * K - r, DotY() - r, 2 * r, 2 * r, r)
        }
    loop picking ? 0 : BTN.Length {
        r := BtnRect(A_Index)
        Round4(sel = -A_Index ? 0x50FFFFFF : 0x26FFFFFF, 0x40FFFFFF, r[1], r[2], r[3], r[4], 21 * K)
        Text(BTN[A_Index][1], fSmall, 0xF0FFFFFF, r[1], r[2], r[3], r[4])
    }
    Push(alpha)
    Critical(was)
}
Push(alpha) {
    static pt := Buffer(8, 0), sz := Buffer(8), bf := Buffer(4)
    NumPut("int", W, "int", H, sz)
    NumPut("uchar", 0, "uchar", 0, "uchar", alpha, "uchar", 0, bf)
    DllCall("gdiplus\GdipFlush", "ptr", G, "int", 1)
    DllCall("UpdateLayeredWindow", "ptr", win.Hwnd, "ptr", 0, "ptr", pt, "ptr", sz, "ptr", mdc, "ptr", pt, "uint", 0, "ptr", bf, "uint", 2)
}
