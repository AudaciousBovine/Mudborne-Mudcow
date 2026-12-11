"""Builds the shop preset JSON files for MudcowQoL from the game's own data.

    python tools/gen_shop_presets.py <path to Mudborne/game>

vanilla_sorted: every vendor's exact stock and prices, sorted into Tool /
Machine / Furniture tabs, and into Buy (a single bug or frog, or free) or Craft
(anything made from materials). mudcow + mudcow_overhaul start from it and add the
Craft recipes below (edit those presets by hand afterwards; this script only
rewrites vanilla_sorted unless --all is given).
"""
import json, os, re, sys
from lupa import luajit21

ARGS = [a for a in sys.argv[1:] if not a.startswith('--')]
GAME = ARGS[0] if ARGS else '/mnt/user-data/uploads/Mudborne/Mudborne/game'
OUT = os.path.join(os.path.dirname(__file__), '..', 'src', 'MudcowQoL', 'presets')
ALL = '--all' in sys.argv

L = luajit21.LuaRuntime()
dictionary = L.execute(open(os.path.join(GAME, 'resources/re_dictionary.lua'), encoding='utf-8').read())

VENDORS = { 'npc1': 'hopert', 'npc2': 'ribbert', 'npc3': 'kroaka', 'npc4': 'annura', 'npc6': 'chauna', 'npc7': 'dumeril' }

# which tab each game category goes in
TOOL = { 'tools', 'liquids' }
FURNITURE = { 'decoration', 'furniture', 'flooring', 'notes' }
def tab_of(oid, cat):
    if oid.startswith('bucket') or oid == 'spaper': return 'tool'
    if oid in ('bed',) or oid.startswith('box') or oid.startswith('crate'): return 'furniture'
    if cat in TOOL: return 'tool'
    if cat in FURNITURE: return 'furniture'
    return 'machine'

TABS = [ ('tool', 'hammer1'), ('machine', 'cultivator'), ('furniture', 'crate1') ]

npc_src = open(os.path.join(GAME, 'mobjs/mo_npc.lua'), encoding='utf-8').read()
stock_src = npc_src[npc_src.index('stock = function(self)'):npc_src.index('for s=1,#stock do')]

def stock_lists(npc):
    i = stock_src.find("self.oid == '%s'" % npc)
    if i < 0: return [], []
    j = stock_src.find("self.oid == '", i + 10)
    blk = stock_src[i:j if j > 0 else None]
    lists = [re.findall(r"'([a-z0-9_]*)'", m) for m in re.findall(r"stock = \{(.*?)\}", blk, re.S)]
    lists = [[x for x in l if x] for l in lists]
    return (lists[0], lists[1]) if len(lists) > 1 else (lists[0], lists[0])

def price(oid):
    d = dictionary[oid]
    r = d['recipe'] if d else None
    if not r: return None, None
    out = []
    for k in (2, 3, 4):
        ing = r[k]
        if ing and ing[1]: out.append([ing[1], ing[2]])
    return out, r[1]

def is_currency(oid):
    return oid.startswith('critter') or oid.startswith('frog')

def mode_of(price):
    if len(price) == 0: return 'buy'
    if len(price) == 1 and is_currency(price[0][0]): return 'buy'
    return 'craft'

def vendor_file(npc):
    awake, dream = stock_lists(npc)
    order = []
    for x in awake + dream:
        if x not in order: order.append(x)
    tabs = { t: [] for t, _ in TABS }
    for oid in order:
        d = dictionary[oid]
        if not d: continue
        buy, count = price(oid)
        if buy is None: continue
        e = { 'item': oid }
        if (oid in awake) != (oid in dream): e['world'] = 'awake' if oid in awake else 'dream'
        # bugs and frogs are the currency: one of them alone is a Buy, anything
        # else is made from materials, so it's a Craft (free items are a Buy)
        e[mode_of(buy)] = buy
        if count and count > 1: e['count'] = count
        tabs[tab_of(oid, d['category'])].append(e)
    used = { m for t in tabs.values() for e in t for m in ('buy', 'craft') if m in e }
    return {
        'name': VENDORS[npc],
        'modes': [m for m in ('buy', 'craft') if m in used],
        'tabs': [ { 'id': t, 'icon': icon, 'items': tabs[t] } for t, icon in TABS if tabs[t] ],
    }

# Mudcow: the prop tools are crafted from the vanilla tool plus logs
CRAFTS = {
    'npc1': [ ('tool', { 'item': 'hammer_prop', 'craft': [['hammer1', 1], ['log', 5]] }) ],
    'npc2': [ ('tool', { 'item': 'shovel_prop', 'craft': [['shovel1', 1], ['log', 5]] }) ],
    'npc3': [ ('tool', { 'item': 'hammer_prop2', 'craft': [['hammer2', 1], ['log', 10]] }),
              ('tool', { 'item': 'shovel_prop2', 'craft': [['shovel2', 1], ['log', 10]] }) ],
}

# Mudcow: Hopert makes the crafting bench (placeholder price; materials, so Craft)
BENCH_BUY = { 'item': 'mudcow_bench', 'craft': [['log', 10], ['crate1', 1]] }
# what the bench itself crafts
BENCH_FILE = {
    'name': 'bench', 'modes': ['craft'],
    'tabs': [ { 'id': 'tool', 'icon': 'hammer1', 'items': [ e for _, es in CRAFTS.items() for _, e in es ] } ],
}

def dump(preset, name, data):
    d = os.path.join(OUT, preset)
    os.makedirs(d, exist_ok=True)
    # one item per line keeps the files easy to read and edit
    lines = ['{', '  "name": %s,' % json.dumps(data['name']), '  "modes": %s,' % json.dumps(data['modes']), '  "tabs": [']
    for ti, t in enumerate(data['tabs']):
        lines.append('    { "id": %s, "icon": %s, "items": [' % (json.dumps(t['id']), json.dumps(t['icon'])))
        for ii, e in enumerate(t['items']):
            lines.append('      ' + json.dumps(e) + (',' if ii < len(t['items']) - 1 else ''))
        lines.append('    ]}' + (',' if ti < len(data['tabs']) - 1 else ''))
    lines.append('  ]')
    lines.append('}')
    open(os.path.join(d, name + '.json'), 'w').write('\n'.join(lines) + '\n')

for npc, name in VENDORS.items():
    base = vendor_file(npc)
    dump('vanilla_sorted', name, base)
    if ALL:
        for preset in ('mudcow', 'mudcow_overhaul'):
            data = json.loads(json.dumps(base))
            if npc == 'npc1':
                for t in data['tabs']:
                    if t['id'] == 'machine': t['items'].append(BENCH_BUY)
            if npc in CRAFTS:
                if 'craft' not in data['modes']: data['modes'].append('craft')
                for tab, e in CRAFTS[npc]:
                    for t in data['tabs']:
                        if t['id'] == tab: t['items'].append(e)
            dump(preset, name, data)
    print(name, [ (t['id'], len(t['items'])) for t in base['tabs'] ])
if ALL:
    for preset in ('mudcow', 'mudcow_overhaul'):
        dump(preset, 'bench', BENCH_FILE)
