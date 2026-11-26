#!/usr/bin/env python3
"""City Simulator UI review mock. HTML is the source for later Roblox UI export."""
import html
import os

HERE = os.path.dirname(os.path.abspath(__file__))
STYLE = os.environ.get("UI_STYLE", "glass")
FONTS = (
    "<link rel='preconnect' href='https://fonts.googleapis.com'>"
    "<link href='https://fonts.googleapis.com/css2?family=Source+Sans+3:wght@400;500;600;700;800&display=block' rel='stylesheet'>"
)


def dn(name):
    return f" data-n='{name}'" if name else ""


def T(text, size=22, cls="", name=None, style=""):
    value = html.escape(str(text), quote=True)
    return f"<span class='txt {cls}'{dn(name)} style='font-size:{size}px;{style}'>{value}</span>"


def grp(name, inner, anchor="C"):
    return f"<div class='abs fill grp' data-g='{name}' data-a='{anchor}' style='pointer-events:none'>{inner}</div>"


def box(x, y, w, h, inner="", cls="", name=None, style=""):
    return (f"<div class='abs {cls}'{dn(name)} "
            f"style='left:{x}px;top:{y}px;width:{w}px;height:{h}px;{style}'>{inner}</div>")


def button(x, y, w, h, label, name, active=False, small=False):
    cls = "tool active" if active else "tool"
    if small:
        cls += " compact"
    return box(x, y, w, h, f"<b>{html.escape(label)}</b>", cls, name)


def stat_row(y, label, value, name=None, accent=""):
    return (box(24, y, 355, 34,
                f"<span class='rowlabel'>{html.escape(label)}</span>"
                f"<span class='rowvalue {accent}'{dn(name)}>{html.escape(value)}</span>",
                "statrow", style="display:flex;align-items:center;justify-content:space-between") )


def world():
    # Keep the user-provided city screenshot as a temporary 3D scene proxy in the review mock.
    return "<div class='world'></div>"


def roblox_topbar():
    return ("<div class='rbx' style='left:720px;top:6px;width:480px;height:50px'>"
            "Roblox top bar / safe area</div>")


def left_tools():
    categories = [
        ("RD", "Roads", True), ("TR", "Transit", False), ("PW", "Power", False), ("WT", "Water", False),
        ("RS", "Homes", False), ("CM", "Shops", False), ("IN", "Industry", False), ("SV", "Services", False),
        ("HL", "Health", False), ("ED", "Education", False), ("PK", "Parks", False), ("DT", "Districts", False),
        ("TV", "Traffic", False), ("UT", "Utilities", False), ("LV", "Land value", False), ("BL", "Bulldoze", False),
    ]
    cells = []
    for i, (glyph, label, active) in enumerate(categories):
        x = 10 + (i % 4) * 38
        y = 52 + (i // 4) * 70
        cells.append(button(x, y, 34, 62, glyph, f"Tool_{label.replace(' ', '')}", active, True))
    return grp("LeftTools", "".join(cells), "L")


def bottom_hud():
    categories = [("SEL", "Select"), ("RD", "Road"), ("ZN", "Zone"), ("BLD", "Build"),
                  ("PW", "Power"), ("WT", "Water"), ("SV", "Services"), ("TR", "Transit"),
                  ("PK", "Parks"), ("DT", "Districts"), ("TB", "Terrain"), ("VIEW", "Views")]
    cells = []
    start, gap, width = 280, 116, 108
    for i, (code, label) in enumerate(categories):
        cells.append(box(start + i * gap, 12, width, 60,
                         f"<b>{code}</b><small>{label}</small>",
                         "docktool" + (" selected" if i == 0 else ""),
                         f"Dock_{label.replace(' ', '')}"))
    top = "".join(cells)
    top += box(16, 12, 240, 62,
               "<b class='level'>1</b><span class='cityname'>NEW CITY</span><small>STARTING TOWN</small>",
               "citypill", "CityLevel")
    top += box(1690, 12, 214, 62,
               "<small>TREASURY</small><b class='cash'>$100,000</b>",
               "cashpill", "Treasury")
    return grp("BottomDock", f"<div class='bottomdock'>{top}</div>", "B")


def sim_bar():
    return grp("SimulationBar",
        "<div class='simbar'>"
        "<div class='simleft'><button class='simkey' data-n='PauseButton'>Ⅱ</button><button class='simkey'>▶</button><button class='simkey'>▶▶</button>"
        "<span class='simtime' data-n='DateText'>DAY 1 · 08:00</span></div>"
        "<div class='simcity' data-n='CityName'>NEW CITY</div>"
        "<div class='simright'><span class='weather'>CLEAR&nbsp; 22°</span><span class='population' data-n='PopulationText'>0 POP.</span>"
        "<span class='income' data-n='IncomeText'>+$0 / TICK</span><span class='speed'>SPEED&nbsp; 1×</span></div></div>", "B")


def population_panel():
    body = "<div class='panel-title'>CITY POPULATION</div><div class='bigmetric'><b data-n='PopulationValue'>0</b><small>RESIDENTS</small></div>"
    body += "<div class='rule'></div>"
    body += stat_row(168, "Households", "0 / 0", "HouseholdsValue")
    body += stat_row(207, "Available jobs", "0", "JobsValue")
    body += stat_row(246, "Employed residents", "0", "EmployedValue")
    body += stat_row(285, "Unemployment", "0%", "UnemploymentValue")
    body += stat_row(324, "City happiness", "55 / 100", "HappinessValue", "good")
    body += "<div class='demand-title'>DEMAND</div>"
    for i, (label, percent, color) in enumerate([("Residential", "40%", "res"), ("Commercial", "40%", "com"), ("Industrial", "40%", "ind")]):
        y = 584 + i * 44
        body += (f"<div class='demandrow' style='top:{y}px'><span>{label}</span><b>{percent}</b>"
                 f"<i class='{color}' style='width:40%'></i></div>")
    body += "<div class='panel-foot'>Starting values from the simulator</div>"
    return grp("PopulationPanel",
        f"<div class='overview' data-n='PopulationPanelFrame'><header><span class='panelglyph'>POP</span>"
        f"<span>POPULATION</span><button class='close' data-n='ClosePopulation'>×</button></header>{body}</div>", "TL")


def menu():
    items = [("CITY", "City overview"), ("ECON", "Economy"), ("TRAFFIC", "Traffic"),
             ("UTIL", "Utilities"), ("GOALS", "Milestones"), ("SAVE", "Save city")]
    buttons = []
    for i, (code, text) in enumerate(items):
        buttons.append(box(20, 100 + i * 58, 274, 48,
                           f"<b>{code}</b><span>{text}</span><i>›</i>", "menuitem", f"Menu{text.replace(' ', '')}"))
    return grp("QuickMenu", "<div class='quickmenu'><header>CITY MANAGER</header>" + "".join(buttons) + "</div>", "TR")


def inspection_panel():
    rows = "".join([
        "<div class='inspectrow'><span>ZONE TYPE</span><b>Residential</b></div>",
        "<div class='inspectrow'><span>BUILDING LEVEL</span><b>1 / 5</b></div>",
        "<div class='inspectrow'><span>RESIDENTS</span><b data-n='InspectResidents'>0 / 4</b></div>",
        "<div class='inspectrow'><span>ROAD ACCESS</span><b class='good'>Connected</b></div>",
        "<div class='inspectrow'><span>POWER / WATER</span><b class='warn'>Not supplied</b></div>",
        "<div class='inspectrow'><span>LAND VALUE</span><b data-n='InspectLandValue'>25</b></div>",
    ])
    return grp("InspectionPanel",
        "<div class='inspect'><header><span class='address' data-n='InspectTitle'>RESIDENTIAL LOT</span>"
        "<button class='close' data-n='CloseInspect'>×</button></header><div class='inspectbody'>"
        "<div class='inspectstate'><b>NO BUILDING</b><span>Zone this cell and connect a road to start growth.</span></div>"
        + rows + "<button class='inspectaction' data-n='InspectAction'>ZONE THIS AREA</button></div></div>", "R")


def states():
    rows = []
    states_data = [("Default", "tool"), ("Selected", "tool active"), ("Hover", "tool hover"),
                   ("Disabled", "tool disabled"), ("Alert", "tool alert")]
    for i, (label, cls) in enumerate(states_data):
        rows.append(box(100 + (i % 3) * 350, 180 + (i // 3) * 130, 300, 90,
                        f"<b>ROAD</b><small>{label}</small>", cls, f"State{label}"))
    return "<div class='statepage'><h1>INTERACTION STATES</h1><p>Shared button styles · normal, selected, hover, unavailable, alert</p>" + "".join(rows) + "</div>"


def s_style():
    ref = "ref.png"
    pal = "ref_palette.png"
    out = "<div class='stylepage'>"
    out += "<header><h1>STYLE STUDY</h1><span>Measured from the supplied Cities: Skylines interface reference</span></header>"
    out += f"<div class='style-reference'><img src='{ref}'><img class='palette' src='{pal}'></div>"
    out += "<div class='token-notes'><h2>READ FROM THE REFERENCE</h2>"
    out += "<p>Panel sample: <b>#2b4154</b> (43% of selected UI crop)</p><p>Secondary surfaces: <b>#1f2d37</b>, <b>#425868</b></p>"
    out += "<p>Measured edge run: about 6 source pixels; scale down for the 1920 design canvas.</p>"
    out += "<p>Look: flat dark-blue glass, cool gray text, thin edge, restrained cyan/green status color.</p></div>"
    out += "<div class='sample-controls'><div class='samplebox'>CITY OVERVIEW <b>0</b><small>STARTING POPULATION</small></div>"
    out += "<button class='sample-button'>DEFAULT</button><button class='sample-button selected'>SELECTED</button>"
    out += "<button class='sample-button disabled'>UNAVAILABLE</button><div class='swatch cyan'>ACCENT · #45c2ed</div><div class='swatch green'>STATUS · #56c37a</div></div></div>"
    return out


def s_hud(phone=False):
    out = world() + roblox_topbar() + left_tools() + population_panel() + bottom_hud() + sim_bar()
    if not phone:
        out += "<div class='previewnote'>DESIGN PREVIEW · UI TEXT ABBREVIATIONS ARE TEMPORARY ICON PLACEHOLDERS</div>"
    else:
        out += "<div class='rbx thumb' style='left:100px;top:740px;width:200px;height:200px'>THUMBSTICK</div>"
        out += "<div class='rbx jump' style='left:1610px;top:755px;width:190px;height:190px'>JUMP</div>"
    return out


def s_population():
    return world() + roblox_topbar() + left_tools() + population_panel() + bottom_hud() + sim_bar()


def s_inspect():
    return world() + roblox_topbar() + left_tools() + bottom_hud() + sim_bar() + inspection_panel()


JS = """
<script>
const q=new URLSearchParams(location.search);
if(q.get('style'))document.getElementById('preset').href='styles/'+q.get('style')+'.css';
function fit(){const w=document.getElementById('wrap');if(q.has('raw')){w.style.transform='none';return;}const h=document.getElementById('stage').offsetHeight;const s=Math.min(innerWidth/1920,innerHeight/h);w.style.transform='scale('+s+')';w.style.left=((innerWidth-1920*s)/2)+'px';w.style.top=((innerHeight-h*s)/2)+'px';}
addEventListener('resize',fit);addEventListener('load',fit);fit();
window.checkOverflow=()=>{
  const stage=document.getElementById('stage'), overflow=[];
  for(const el of stage.querySelectorAll('*')){
    const s=getComputedStyle(el); if(s.display==='none'||s.visibility==='hidden'||s.position==='absolute'&&el.classList.contains('world'))continue;
    const r=el.getBoundingClientRect(), p=stage.getBoundingClientRect();
    if(r.width&&r.height&&(r.left<p.left-1||r.top<p.top-1||r.right>p.right+1||r.bottom>p.bottom+1))overflow.push({tag:el.tagName,cls:String(el.className).slice(0,60),text:(el.innerText||'').slice(0,45),rect:[Math.round(r.left-p.left),Math.round(r.top-p.top),Math.round(r.width),Math.round(r.height)]});
  }
  return {overflow,broken:[...document.images].filter(i=>i.complete&&!i.naturalWidth).map(i=>i.src)};
};
if(q.has('check'))setTimeout(()=>console.log(JSON.stringify(checkOverflow())),300);
</script>"""


def page(title, body, height=1080):
    return ("<!doctype html><html><head><meta charset='utf-8'>"
            f"<title>{html.escape(title)}</title><meta name='viewport' content='width=device-width,initial-scale=1'>{FONTS}"
            "<link rel='stylesheet' href='kit.css'><link id='preset' rel='stylesheet' href='styles/" + STYLE + ".css'>"
            "<link rel='stylesheet' href='style.css'></head><body>"
            f"<div id='wrap'><div id='stage' style='height:{height}px'>{body}</div></div>{JS}</body></html>")


PAGES = [
    ("style.html", "Style study", s_style, 1080),
    ("hud.html", "City Simulator HUD", lambda: s_hud(False), 1080),
    ("hud_phone.html", "City Simulator phone HUD", lambda: s_hud(True), 1080),
    ("population.html", "Population panel", s_population, 1080),
    ("inspect.html", "Building inspection", s_inspect, 1080),
    ("states.html", "UI interaction states", states, 700),
]


def index():
    cards = "".join(
        f"<a href='{name}'><iframe src='{name}?raw'></iframe><b>{title}</b></a>"
        for name, title, _, _ in PAGES
    )
    return ("<!doctype html><meta charset='utf-8'><title>City Simulator UI</title>"
            "<style>body{margin:0;padding:24px;background:#17212a;color:#edf3f6;font:16px 'Source Sans 3',sans-serif}"
            ".grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(360px,1fr));gap:18px}"
            "a{display:block;color:inherit;background:#202d38;border:1px solid #435565;border-radius:8px;overflow:hidden;text-decoration:none}"
            "iframe{width:100%;height:240px;border:0;pointer-events:none}b{display:block;padding:12px}</style>"
            "<h1>City Simulator UI review</h1><p>Open the style study and main HUD first.</p><div class='grid'>" + cards + "</div>")


if __name__ == "__main__":
    for filename, title, build, height in PAGES:
        with open(os.path.join(HERE, filename), "w", encoding="utf-8") as f:
            f.write(page(title, build(), height))
    with open(os.path.join(HERE, "index.html"), "w", encoding="utf-8") as f:
        f.write(index())
    print(f"wrote {len(PAGES)} pages")
