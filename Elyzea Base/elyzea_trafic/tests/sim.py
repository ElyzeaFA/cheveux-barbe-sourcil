"""Banc de test hors jeu d'elyzea_trafic (côté serveur).

Lance : python3 tests/sim.py
- Lua 5.4 (lupa) avec les natives FiveM, elyzea_core, elyzea_inventory et elyzea_police simulés (tests/sim_env.lua)
- MySQL simulé par SQLite (les requêtes MariaDB utilisées par la ressource sont traduites)
- Scénarios : propriété, culture, mélangeur (effets, mutations, valeur), labo, téléphone (commande,
  négociation, livraison), dealers, employés, blanchiment, chaleur, anti-triche, persistance après redémarrage.
"""
import json
import os
import re
import sqlite3
import sys
import tempfile

import lupa.lua54 as L

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHARED = ['config/config.lua', 'config/recipes.lua', 'config/stations.lua', 'shared/utils.lua', 'modules/mixing.lua']
SERVER = ['bridge/server.lua', 'server/main.lua', 'server/heat.lua', 'server/properties.lua', 'server/stations.lua', 'server/lab.lua',
          'server/consume.lua', 'modules/phone.lua', 'server/dealers.lua', 'server/employees.lua', 'server/laundering.lua',
          'server/admin.lua', 'server/old_resources.lua']


# ---------------------------------------------------------------- MySQL → SQLite
def translate(sql):
    s = sql
    if s.lstrip().upper().startswith('CREATE TABLE'):
        s = re.sub(r'INT NOT NULL AUTO_INCREMENT PRIMARY KEY', 'INTEGER PRIMARY KEY AUTOINCREMENT', s)
        s = re.sub(r'UNIQUE KEY `\w+` \(([^)]*)\)', r'UNIQUE (\1)', s)
        s = re.sub(r',\s*KEY `\w+` \([^)]*\)', '', s)
        s = re.sub(r'\bKEY `\w+` \([^)]*\),?', '', s)
        s = s.replace('DEFAULT CHARSET=utf8mb4', '')
        s = re.sub(r',\s*\)', ')', s)
        s = re.sub(r'TINYINT\(1\)', 'INTEGER', s)
        s = re.sub(r'VARCHAR\(\d+\)', 'TEXT', s)
        return s
    s = s.replace('INSERT IGNORE', 'INSERT OR IGNORE')
    s = re.sub(r'UNIX_TIMESTAMP\((`?\w+`?)\)', r'\1', s)
    s = re.sub(r'FROM_UNIXTIME\(\?\)', '?', s)
    return s


class DB:
    def __init__(self, path):
        self.c = sqlite3.connect(path)
        self.c.row_factory = sqlite3.Row

    def run(self, kind, sql, params):
        q = translate(sql)
        ps = [] if params is None else [params[i] for i in range(1, len(params) + 1)]
        if 'information_schema.COLUMNS' in q:      # colonne présente ? (MariaDB/MySQL) → PRAGMA SQLite
            cols = [r[1] for r in self.c.execute(f'PRAGMA table_info({ps[0]})')]
            return 1 if ps[1] in cols else 0
        ps = [float(p) if isinstance(p, float) else p for p in ps]
        try:
            cur = self.c.execute(q, ps)
        except Exception as e:
            raise RuntimeError(f'SQL {e}: {q} {ps}')
        self.c.commit()
        if kind == 'insert':
            return cur.lastrowid if cur.rowcount > 0 else None
        if kind == 'update':
            return cur.rowcount
        rows = [dict(r) for r in cur.fetchall()]
        if kind == 'single':
            return rows[0] if rows else None
        if kind == 'scalar':
            return list(rows[0].values())[0] if rows else None
        return rows


def make_runtime(dbpath):
    lua = L.LuaRuntime(unpack_returned_tuples=True)
    db = DB(dbpath)

    def to_lua(v):
        if isinstance(v, dict):
            return lua.table_from({k: to_lua(x) for k, x in v.items()})
        if isinstance(v, list):
            return lua.table_from([to_lua(x) for x in v])
        return v

    def from_lua(v):
        if L.lua_type(v) == 'table':
            keys = list(v.keys())
            if not keys:
                return []
            if all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
                return [from_lua(v[k]) for k in sorted(keys)]
            return {str(k): from_lua(v[k]) for k in keys}
        return v

    lua.globals().py_sql = lambda kind, sql, params: to_lua(db.run(kind, sql, params))
    lua.globals().py_json_encode = lambda v: json.dumps(from_lua(v), ensure_ascii=False)
    lua.globals().py_json_decode = lambda s: to_lua(json.loads(s))
    lua.execute('''
        json = {
            encode = function(v) return py_json_encode(v) end,
            decode = function(s) if type(s) ~= 'string' or s == '' then error('json vide') end return py_json_decode(s) end,
        }
        local function mk(kind)
            local t = { await = function(sql, p) return py_sql(kind, sql, p) end }
            return setmetatable(t, { __call = function(_, sql, p, cb) local r = py_sql(kind, sql, p) if cb then cb(r) end return r end })
        end
        MySQL = { query = mk('query'), single = mk('single'), scalar = mk('scalar'), insert = mk('insert'), update = mk('update'),
                  ready = { await = function() end } }
        MySQL.prepare = MySQL.query
    ''')

    def load(rel):
        src = open(os.path.join(ROOT, rel), encoding='utf-8').read()
        f = lua.eval('function(s, n) local f, e = load(s, "@" .. n) if not f then error(e) end return f end')(src, rel)
        f()

    load('tests/sim_env.lua')
    for f in SHARED + SERVER:
        load(f)
    return lua


# ---------------------------------------------------------------- vérifications
FAILS = []
COUNT = [0]


def check(cond, label):
    COUNT[0] += 1
    if cond:
        print('  ok  ', label)
    else:
        print('  ÉCHEC', label)
        FAILS.append(label)


def main():
    tmp = tempfile.mkdtemp()
    dbpath = os.path.join(tmp, 'trafic.db')
    lua = make_runtime(dbpath)
    G = lua.globals()
    run = lua.eval('function(ms) SIM.run(ms) end')
    call = lua.eval('function(src, name, ...) return SIM.call(src, name, ...) end')
    ex = lua.execute
    ev = lua.eval

    print('— démarrage')
    run(10)
    check(G.T.ready, 'base créée, ressource prête')
    tables = [r[0] for r in sqlite3.connect(dbpath).execute("SELECT name FROM sqlite_master WHERE type='table'")]
    for t in ['sched_properties', 'sched_stations', 'sched_dealers', 'sched_clients', 'sched_laundering', 'sched_players']:
        check(t in tables, f'table {t}')

    # joueur 1 devant le motel
    ex("SIM.addPlayer(1, 'CID1', 326.6, -210.6, 54.1)")
    ex("SIM.fire(1, 'trafic:hello')")
    ex("SIM.players[1].inv = {}")

    print('— propriété')
    ok, msg = call(1, 'property:buy', 'motel_pinkcage')
    check(ok is True, f'achat de la chambre de motel ({msg})')
    check(ev('SIM.players[1].money.bank') == 200000 - 15000, 'payée en banque (15 000 $)')
    ok, msg = call(1, 'property:buy', 'motel_pinkcage')
    check(ok is False, 'pas de double achat')

    print('— culture')
    ex("exports.elyzea_inventory:AddItem(1, 'plant_pot', 2) exports.elyzea_inventory:AddItem(1, 'weed_seed', 2)"
       " exports.elyzea_inventory:AddItem(1, 'water', 10) exports.elyzea_inventory:AddItem(1, 'fertilizer', 5)"
       " exports.elyzea_inventory:AddItem(1, 'grow_lamp', 1) exports.elyzea_inventory:AddItem(1, 'trafic_mixer', 1)"
       " exports.elyzea_inventory:AddItem(1, 'trafic_oven', 1) exports.elyzea_inventory:AddItem(1, 'trafic_shelf', 1)")
    ok, msg = call(1, 'station:place', 'pot', 1000.0, 1000.0, 10.0, 0.0)
    check(ok is False, 'pose refusée loin du joueur')
    ok, sid = call(1, 'station:place', 'pot', 327.6, -210.6, 54.1, 0.0)
    check(ok is True, 'pot posé dans la propriété')
    pot = ev('function() for id, s in pairs(T.stations) do if s.type == "pot" then return id end end end')()
    ok, _ = call(1, 'station:place', 'pot', 327.7, -210.6, 54.1, 0.0)
    check(ok is False, 'deux postes trop proches refusés')
    ok, _ = call(1, 'station:place', 'lamp', 328.4, -210.6, 54.1, 0.0)
    check(ok is True, 'lampe UV posée')
    ok, r = call(1, 'pot:plant', pot, 'weed_seed')
    check(ok is True, 'graine plantée')
    ex("SIM.move(1, 327.6, -209.6, 54.1)")
    for i in range(40):
        call(1, 'pot:water', pot)
        call(1, 'pot:fert', pot)
        ex('T.GrowTick()')
    st = ev(f'T.stations[{pot}].data')
    check(st.stage == 4, f'plante au stade 4 (stade {st.stage}, pousse {st.growth})')
    check((st.quality or 0) >= 70, f'qualité élevée avec un bon entretien ({st.quality} %)')
    ok, r = call(1, 'pot:harvestStart', pot)
    check(ok is True, 'récolte commencée')
    ok2, why = call(1, 'pot:harvestFinish', r)
    check(ok2 is False, 'récolte finie trop tôt refusée et annulée (anti-triche)')
    ok, r = call(1, 'pot:harvestStart', pot)
    run(5000)
    ok, _ = call(1, 'pot:harvestFinish', r)
    raw = ev("exports.elyzea_inventory:GetItemCount(1, 'weed_raw')")
    check(ok is True and raw > 0, f'weed brute récoltée ({raw})')
    rawq = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_raw')[1].metadata.quality")
    check(rawq is not None and rawq >= 70, f'la weed brute garde la qualité ({rawq} %)')

    print('— mélangeur')
    ok, _ = call(1, 'station:place', 'mixer', 326.0, -211.6, 54.1, 0.0)
    mixer = ev('function() for id, s in pairs(T.stations) do if s.type == "mixer" then return id end end end')()
    check(ok is True, 'mélangeur posé')
    ex("exports.elyzea_inventory:AddItem(1, 'energy_drink', 5) exports.elyzea_inventory:AddItem(1, 'cola', 5)"
       " exports.elyzea_inventory:AddItem(1, 'gasoline', 5)")
    ex("SIM.move(1, 326.0, -210.8, 54.1)")
    slot = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_raw')[1].slot")
    ok, why = call(1, 'mixer:start', mixer, slot, 'energy_drink', 3, 'X')
    check(ok is False, 'nom trop court refusé')
    ok, why = call(1, 'mixer:start', mixer, slot, 'energy_drink', 99, 'Purple Haze V2')
    check(ok is False, 'quantité hors limite refusée')
    ok, r = call(1, 'mixer:start', mixer, slot, 'energy_drink', 2, 'Purple Haze V2')
    check(ok is True, 'mélange commencé (2 weed + 2 boissons énergisantes)')
    run(int(r.seconds * 1000) + 10)
    ok, res = call(1, 'mixer:finish', r.token)
    check(ok is True, 'mélange terminé')
    meta = res.meta
    effects = list(meta.effects.values())
    check(meta.strainName == 'Purple Haze V2', 'nom de variété dans les métadonnées')
    check(effects == ['speed'], f'effet Vitesse ajouté ({effects})')
    q = meta.quality
    tier = ev('function(q) return Mixing.Tier(q).label end')(q)
    check(meta.tier == tier, f'palier {meta.tier} pour {q} %')
    mult = ev('function(q) return Mixing.Tier(q).mult end')(q)
    expect = round(35 * mult * (1 + 1 * 0.25))
    check(abs(meta.baseValue - expect) <= 1, f'valeur = 35 × {mult} × 1,25 = {meta.baseValue} $ (attendu ≈ {expect})')
    check(ev("exports.elyzea_inventory:GetItemCount(1, 'energy_drink')") == 3, 'ingrédients retirés (5 → 3)')
    check(ev("exports.elyzea_inventory:GetItemCount(1, 'weed_product')") == 2, '2 weed finies')

    # mutation : produit fini (speed) + cola : speed → low_gravity, puis + glow
    pslot = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_product')[1].slot")
    ok, r = call(1, 'mixer:start', mixer, pslot, 'cola', 1, 'Moon Haze')
    run(int(r.seconds * 1000) + 10)
    ok, res = call(1, 'mixer:finish', r.token)
    eff2 = list(res.meta.effects.values()) if ok else []
    check(ok is True and sorted(eff2) == ['glow', 'low_gravity'], f'mutation Vitesse → Apesanteur puis + Lumineux ({eff2})')
    mut = [[m['from'], m['to']] for m in res.mutations.values()] if ok and res.mutations else []
    check(mut == [['speed', 'low_gravity']], f'mutation signalée ({mut})')

    # anti-triche : le lot change de place pendant le mélange
    rslot = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_raw')[1].slot")
    ok, r = call(1, 'mixer:start', mixer, rslot, 'none', 1, 'Plain Jane')
    ex(f"exports.elyzea_inventory:RemoveItem(1, 'weed_raw', exports.elyzea_inventory:GetItemCount(1, 'weed_raw'), nil, {rslot})")
    run(int(r.seconds * 1000) + 10)
    ok, why = call(1, 'mixer:finish', r.token)
    check(ok is False, f'lot déplacé pendant le mélange : refusé ({why})')
    ex("exports.elyzea_inventory:AddItem(1, 'weed_raw', 6, { quality = 80 })")

    print('— labo (four)')
    ok, _ = call(1, 'station:place', 'oven', 325.0, -211.6, 54.1, 0.0)
    oven = ev('function() for id, s in pairs(T.stations) do if s.type == "oven" then return id end end end')()
    check(ok is True, 'four posé')
    ex("SIM.move(1, 325.0, -210.8, 54.1)")
    ex("exports.elyzea_inventory:AddItem(1, 'meth_chemicals', 10) exports.elyzea_inventory:AddItem(1, 'trafic_acid', 10)")
    LABMS = int(ev('function() local n = 0 for _, st in ipairs(Recipes.Lab.meth_cook.steps) do n = n + st.seconds end return n end')() * 1000) + 10
    ok, r = call(1, 'lab:start', oven, 'meth_cook')
    check(ok is True, f'cuisson lancée ({r if not ok else ""})')
    if ok:
        run(LABMS)
        ok, res = call(1, 'lab:finish', r.token, lua.table_from([1, 1, 1]))
        mq = ev("(exports.elyzea_inventory:Search(1, 'slots', 'meth_raw')[1] or {metadata={}}).metadata.quality")
        check(ok is True and mq is not None and mq >= 85, f'méth brute, qualité avec mini-jeux parfaits ({mq} %)')
        ok, r = call(1, 'lab:start', oven, 'meth_cook')
        if ok:
            run(LABMS)
            ok, res = call(1, 'lab:finish', r.token, lua.table_from([0, 0, 0]))
            qs = sorted([ev(f"exports.elyzea_inventory:Search(1, 'slots', 'meth_raw')[{i}].metadata.quality") for i in (1, 2)])
            check(qs[0] < qs[1], f'mini-jeux ratés : qualité plus basse ({qs})')

    print('— téléphone')
    ex("exports.elyzea_inventory:AddItem(1, 'burner_phone', 1)")
    ok, data = call(1, 'phone:open')
    check(ok is not False and data is not None, 'téléphone ouvert')
    owner = 'CID1'
    nclients = ev(f"U.count(T.clients['{owner}'] or {{}})")
    check(nclients >= 2, f'clients de départ ({nclients})')
    check(ev(f"U.count(T.PlayerData('{owner}').products)") >= 2, 'variétés découvertes enregistrées')
    c = ev(f"function() for _, c in pairs(T.clients['{owner}']) do return c end end")()
    c.prefs.product = 'weed'
    o = ev(f"function(c) return T.CreateOrder('{owner}', c) end")(c)
    check(o is not None, f'commande créée ({o.qty} × {o.strainName}, {o.offer} $)')
    msg = ev(f"T.messages['{owner}'][#T.messages['{owner}']].text")
    check('T\'as' in msg and str(o.offer) in msg, f'message client : « {msg} »')
    # chance de négociation
    ch_low = ev('function(c, o) return T.CounterChance(c, o, o * 0.9) end')(c, 100)
    ch_hi = ev('function(c, o) return T.CounterChance(c, o, o * 2) end')(c, 100)
    check(ch_low > ch_hi and ch_hi <= 0.05, f'contre-offre : {ch_low:.2f} à -10 %, {ch_hi:.2f} à ×2')
    ok, why = call(1, 'phone:counter', o.id, o.offer * 10)
    check(ok is False, 'contre-offre au-delà de ×3 refusée')
    ok, r = call(1, 'phone:accept', o.id)
    check(ok is True and r.spot is not None, f'commande acceptée, point GPS ({r.spot.kind})')
    ok, why = call(1, 'phone:deliver', o.id)
    check(ok is False, f'livraison loin du point refusée ({why})')
    # assez de produit de la bonne variété
    meta = ev(f"function() for k, e in pairs(T.PlayerData('{owner}').products) do if k == '{o.strainKey}' then return e end end end")()
    ex(f"exports.elyzea_inventory:AddItem(1, '{'weed_product'}', 10, Mixing.BuildMeta('weed', '{o.strainName}', T.PlayerData('{owner}').products['{o.strainKey}'].effects, 75))")
    sp = r.spot
    ex(f"SIM.move(1, {sp.x}, {sp.y}, {sp.z})")
    dirty0 = ev("exports.elyzea_inventory:GetItemCount(1, 'black_money')")
    ok, res = call(1, 'phone:deliver', o.id)
    check(ok is True, f'livraison faite ({why if not ok else res.amount})')
    if ok and res.drop:
        run(int(ev('Config.Delivery.dropPayDelay')) * 1000 + 100)
    dirty1 = ev("exports.elyzea_inventory:GetItemCount(1, 'black_money')")
    check(dirty1 - dirty0 == o.offer, f'payé en argent sale ({dirty1 - dirty0} $)')
    check(ev(f"T.GetHeat('{owner}')") > 0, f'la chaleur monte ({ev(chr(84)+chr(46)+"GetHeat(" + repr(owner) + ")")})')
    ok, why = call(1, 'phone:setPrice', o.strainKey, 999999)
    check(ok is False, 'prix absurde refusé')
    ok, r = call(1, 'phone:setPrice', o.strainKey, 60)
    check(ok is True and ev(f"T.PriceOf('{owner}', '{o.strainKey}', 1)") == 60, 'prix de vente fixé à 60 $')
    # refus : chaleur + fidélité
    o2 = ev(f"function(c) return T.CreateOrder('{owner}', c) end")(c)
    loy = c.loyalty
    ok, _ = call(1, 'phone:refuse', o2.id)
    check(ok is True and c.loyalty < loy, 'refus : fidélité en baisse')
    # prospection : échantillon gratuit
    sslot = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_product')[1].slot")
    n0 = ev("exports.elyzea_inventory:GetItemCount(1, 'weed_product')")
    ok, r = call(1, 'phone:sample', sslot)
    check(ok is True and r is not None and ev("exports.elyzea_inventory:GetItemCount(1, 'weed_product')") == n0 - 1,
          f'échantillon donné (chance {r.chance if ok else "?"} %, client gagné : {r.won if ok else "?"})')
    sslot = ev("exports.elyzea_inventory:Search(1, 'slots', 'weed_product')[1].slot")
    ok, why = call(1, 'phone:sample', sslot)
    check(ok is False, f'délai entre deux échantillons ({why})')
    rslot = ev("exports.elyzea_inventory:Search(1, 'slots', 'meth_raw')[1].slot")
    run(int(ev('Config.Clients.sample.cooldown')) * 1000 + 10)
    ok, why = call(1, 'phone:sample', rslot)
    check(ok is False, 'pas d\'échantillon de produit brut')
    # chaleur → probabilité d'alerte police
    check(ev('T.AlertChance(10)') == 0 and 0 < ev('T.AlertChance(50)') < ev('T.AlertChance(100)') <= ev('Config.Heat.maxChance'),
          f"alerte police : 0 % sous {ev('Config.Heat.safe')}, {ev('T.AlertChance(50)'):.0f} % à 50, {ev('T.AlertChance(100)'):.0f} % au maximum")
    a0 = ev('#SIM.alerts')
    ex("math.randomseed(1) for i = 1, 20 do T.MaybeAlert('test' .. i, vector3(0, 0, 0), 100, 'test') end")
    check(ev('#SIM.alerts') > a0, f"chaleur maximale : alertes envoyées à elyzea_police ({ev('#SIM.alerts') - a0} sur 20)")

    print('— dealers')
    ex("SIM.move(1, 114.2, -1960.6, 20.9)")
    cash0 = ev('SIM.players[1].money.cash')
    ok, msg = call(1, 'dealer:hire', 'grove')
    check(ok is True, f'dealer recruté à Grove Street ({msg})')
    check(cash0 - ev('SIM.players[1].money.cash') == ev('Config.Dealers.hireCost'), 'recrutement payé en liquide')
    dealer = ev('function() for id in pairs(T.dealers) do return id end end')()
    pslot = ev(f"exports.elyzea_inventory:Search(1, 'slots', 'weed_product', {{ strainKey = '{o.strainKey}' }})[1].slot")
    have = ev(f"exports.elyzea_inventory:GetSlot(1, {pslot}).count")
    ok, r = call(1, 'dealer:deposit', dealer, pslot, have)
    check(ok is True, f'{have} unités confiées au dealer ({r if ok is not True else ""})')
    units0 = sum(s.count for s in ev(f'T.dealers[{dealer}].stock').values())
    for _ in range(10):
        ex('T.DealerTick()')
    units1 = sum(s.count for s in ev(f'T.dealers[{dealer}].stock').values())
    dcash = ev(f'T.dealers[{dealer}].cash')
    check(units1 < units0 and dcash > 0, f'ventes automatiques : stock {units0} → {units1}, caisse {dcash} $')
    sold = units0 - units1
    check(dcash <= sold * 60, f'le dealer garde sa commission ({dcash} $ pour {sold} unités à 60 $)')
    ex("SIM.move(1, 300, 300, 30)")
    ok, why = call(1, 'dealer:collect', dealer)
    check(ok is False, 'récupération à distance refusée')
    ex("SIM.move(1, 114.2, -1960.6, 20.9)")
    d0 = ev("exports.elyzea_inventory:GetItemCount(1, 'black_money')")
    ok, r = call(1, 'dealer:collect', dealer)
    check(ok is True and ev("exports.elyzea_inventory:GetItemCount(1, 'black_money')") - d0 == dcash, 'argent du dealer récupéré (sale)')

    print('— employés')
    ex("SIM.move(1, 326.6, -210.6, 54.1)")
    ok, msg = call(1, 'property:hire', 'motel_pinkcage', 'botaniste')
    check(ok is True, f'botaniste embauché ({msg})')
    ok, _ = call(1, 'property:cash', 'motel_pinkcage', 'deposit', 5000)
    prop = ev("T.PropByType('motel_pinkcage')")
    check(ok is True and prop.cashBox == 5000, 'caisse des salaires : 5 000 $')
    ex(f"SIM.move(1, 327.6, -209.6, 54.1)")
    ok, _ = call(1, 'station:place', 'shelf', 324.0, -209.0, 54.1, 0.0)
    shelf = ev('function() for id, s in pairs(T.stations) do if s.type == "shelf" then return id end end end')()
    check(ok is True, 'étagère posée')
    ex(f"exports.elyzea_inventory:AddItem('trafic_shelf_{shelf}', 'water', 20) exports.elyzea_inventory:AddItem('trafic_shelf_{shelf}', 'weed_seed', 3)"
       f" exports.elyzea_inventory:AddItem('trafic_shelf_{shelf}', 'fertilizer', 10)")
    ex(f"T.stations[{pot}].data.water = 0")
    ex('T.EmployeeTick()')
    check(prop.cashBox < 5000, f'salaire payé depuis la caisse ({prop.cashBox} $)')
    check(ev(f'T.stations[{pot}].data.plant') is not None, 'le botaniste replante le pot vide avec une graine de l\'étagère')
    ex('T.EmployeeTick()')
    w = ev(f'T.stations[{pot}].data.water')
    check(w > 0, f'puis il l\'arrose avec l\'eau de l\'étagère (eau {w})')
    ex('T.PropByType("motel_pinkcage").cashBox = 0')
    ex('T.EmployeeTick()')
    emp = ev('T.PropByType("motel_pinkcage").employees[1]')
    check(emp.status == 'unpaid', f'caisse vide : employé non payé, il ne travaille pas ({emp.status})')

    print('— blanchiment')
    ex("SIM.move(1, 1136.0, -989.5, 46.1)")
    ok, msg = call(1, 'biz:buy', 'laverie_mirror')
    check(ok is True, f'laverie achetée ({msg})')
    ex("exports.elyzea_inventory:AddItem(1, 'black_money', 50000)")
    ok, why = call(1, 'biz:deposit', 'laverie_mirror', 40000)
    check(ok is False, f'dépôt au-delà du plafond journalier refusé ({why})')
    ok, _ = call(1, 'biz:deposit', 'laverie_mirror', 10000)
    check(ok is True, '10 000 $ sales déposés')
    ok, why = call(1, 'biz:deposit', 'laverie_mirror', 1000)
    check(ok is False, f'un seul dépôt à la fois ({why})')
    bank0 = ev('SIM.players[1].money.bank')
    ok, why = call(1, 'biz:collect', 'laverie_mirror')
    check(ok is False, f'récupération avant la fin refusée ({why})')
    run(40 * 60 * 1000 + 1000)
    ok, _ = call(1, 'biz:collect', 'laverie_mirror')
    gain = ev('SIM.players[1].money.bank') - bank0
    check(ok is True and gain == 8800, f'argent propre en banque après 40 min ({gain} $ = 10 000 − 12 %)')
    ok, _ = call(1, 'biz:collect', 'laverie_mirror')
    check(ok is False, 'pas de double récupération')

    print('— police')
    ex("SIM.addPlayer(2, 'COP', 327.6, -209.6, 54.1) SIM.police[2] = true SIM.fire(2, 'trafic:hello')")
    ok, _ = call(2, 'station:dismantle', pot)
    check(ok is True and ev(f'T.stations[{pot}]') is None, 'policier en service : pot démantelé')
    ok, _ = call(1, 'station:dismantle', mixer)
    check(ok is False, 'non-policier : démantèlement refusé')
    alerts = ev('#SIM.alerts')
    print(f'        (alertes police envoyées pendant le test : {alerts})')

    print('— chaleur')
    h0 = ev(f"T.GetHeat('{owner}')")
    run(30 * 60 * 1000)
    check(ev(f"T.GetHeat('{owner}')") < h0 or h0 == 0, 'la chaleur redescend avec le temps')

    print('— dealers de groupe')
    # groupe 7 « Les Verts » : 3 = membre avec la permission (recrute), 5 = autre membre avec la permission, 4 = membre sans permission
    ex("SIM.addPlayer(3, 'G3', -180.0, -1630.0, 33.6) SIM.addPlayer(4, 'G4', -180.0, -1630.0, 33.6) SIM.addPlayer(5, 'G5', -180.0, -1630.0, 33.6)")
    ex("SIM.groups[3] = { id = 7, label = 'Les Verts', perms = { trafic_dealers = true } }"
       " SIM.groups[4] = { id = 7, label = 'Les Verts', perms = {} }"
       " SIM.groups[5] = { id = 7, label = 'Les Verts', perms = { trafic_dealers = true } }")
    for p_ in (3, 4, 5):
        ex(f"SIM.fire({p_}, 'trafic:hello')")
    info, _ = call(3, 'dealer:spotInfo', 'chamberlain')
    check(info is not None and info.group == 'Les Verts', f'coin de deal : recrutement pour le groupe ({info.group if info else None})')
    ok, msg = call(3, 'dealer:hire', 'chamberlain')
    gdealer = ev('function() for id, d in pairs(T.dealers) do if d.spot == "chamberlain" then return id end end end')()
    check(ok is True and ev(f'T.dealers[{gdealer}].group') == 7, f'dealer du groupe recruté ({msg})')
    ex("exports.elyzea_inventory:AddItem(5, 'weed_product', 20, Mixing.BuildMeta('weed', 'Green Crack', { 'speed', 'glow' }, 80))")
    gslot = ev("exports.elyzea_inventory:Search(5, 'slots', 'weed_product')[1].slot")
    ok, r = call(5, 'dealer:deposit', gdealer, gslot, 20)
    check(ok is True, 'un autre membre avec la permission réapprovisionne le dealer du groupe')
    ok, why = call(4, 'dealer:info', gdealer)
    check(ok is not None and ok.other, 'membre sans la permission : pas de gestion')
    ok, why = call(4, 'dealer:collect', gdealer)
    check(ok is False, f'membre sans la permission : pas de récupération ({why})')
    for _ in range(6):
        ex('T.DealerTick()')
    gcash = ev(f'T.dealers[{gdealer}].cash')
    msgs5 = ev("function() local n = 0 for _, m in ipairs(T.messages['G5'] or {}) do if m.from == 'dealer' then n = n + 1 end end return n end")()
    check(gcash > 0 and msgs5 > 0, f'ventes du dealer du groupe ({gcash} $), les membres avec la permission sont prévenus')
    d0 = ev("exports.elyzea_inventory:GetItemCount(5, 'black_money')")
    ok, _ = call(5, 'dealer:collect', gdealer)
    check(ok is True and ev("exports.elyzea_inventory:GetItemCount(5, 'black_money')") - d0 == gcash, 'un membre avec la permission récupère l\'argent')
    team = ev("function() return T.MyDealers('G5', 5) end")()
    check(len(list(team.values())) == 1 and team[1].group == 'Les Verts', 'onglet Équipe : le dealer du groupe apparaît')
    pub = ev(f"function() return T.PublicDealer(T.dealers[{gdealer}], 'G4', 4).mine end")()
    check(pub is False and ev(f"function() return T.PublicDealer(T.dealers[{gdealer}], 'G5', 5).mine end")() is True, 'PNJ : « Gérer » seulement pour les membres avec la permission')

    print('— dépouiller un dealer')
    # réapprovisionne le dealer du groupe pour le braquage
    ex("exports.elyzea_inventory:AddItem(3, 'weed_product', 30, Mixing.BuildMeta('weed', 'Green Crack', { 'speed', 'glow' }, 80))")
    gslot = ev("exports.elyzea_inventory:Search(3, 'slots', 'weed_product')[1].slot")
    call(3, 'dealer:deposit', gdealer, gslot, 30)
    ex(f"T.dealers[{gdealer}].cash = 1000")
    ex("SIM.addPlayer(6, 'R6', -180.0, -1630.0, 33.6) SIM.fire(6, 'trafic:hello')")
    ok, why = call(6, 'dealer:robStart', gdealer)
    check(ok is False, f'sans arme : refusé ({why})')
    ex("SIM.players[6].weapon = joaat('WEAPON_PISTOL') SIM.players[4].weapon = joaat('WEAPON_PISTOL') SIM.players[2].weapon = joaat('WEAPON_PISTOL')")
    ok, why = call(4, 'dealer:robStart', gdealer)
    check(ok is False, f'membre du même groupe : refusé ({why})')
    ex("SIM.move(2, -180.0, -1630.0, 33.6)")
    ok, why = call(2, 'dealer:robStart', gdealer)
    check(ok is False, f'policier en service : refusé ({why})')
    ex("SIM.client['trafic:dealerRobbed'] = {}")
    ok, r = call(6, 'dealer:robStart', gdealer)
    check(ok is True, 'braqueur armé : la menace commence')
    alerted = sorted({e.target for e in ev("SIM.client['trafic:dealerRobbed']").values()})
    check(alerted == [3, 5], f'alerte avec point sur la carte pour le recruteur et les membres avec la permission ({alerted})')
    ok2, why = call(6, 'dealer:robFinish', r.token)
    check(ok2 is False, 'braquage fini trop tôt : refusé')
    ok, r = call(6, 'dealer:robStart', gdealer)
    run(int(r.seconds * 1000))
    ex("SIM.players[6].weapon = nil")
    ok2, why = call(6, 'dealer:robFinish', r.token)
    check(ok2 is False, f'arme rangée pendant la menace : raté ({why})')
    ex("SIM.players[6].weapon = joaat('WEAPON_PISTOL')")
    ok, r = call(6, 'dealer:robStart', gdealer)
    run(int(r.seconds * 1000))
    units0 = sum(e.count for e in ev(f'T.dealers[{gdealer}].stock').values())
    ex("T.__RobOutcome = T.RobOutcome T.RobOutcome = function() return 'give' end")
    dirty0 = ev("exports.elyzea_inventory:GetItemCount(6, 'black_money')")
    ok, res = call(6, 'dealer:robFinish', r.token)
    units1 = sum(e.count for e in ev(f'T.dealers[{gdealer}].stock').values())
    got = ev("exports.elyzea_inventory:GetItemCount(6, 'weed_product')")
    check(ok is True and res.outcome == 'give' and res.units == got == units0 - units1 and 0.3 * units0 - 1 <= got <= 0.6 * units0 + 1,
          f'le dealer cède : {got} unités sur {units0} et {res.cash if ok else "?"} $ sale')
    m = ev("exports.elyzea_inventory:Search(6, 'slots', 'weed_product')[1].metadata")
    check(m.strainName == 'Green Crack' and m.quality == 80, 'les produits volés gardent leur variété et leur qualité')
    check(ev("exports.elyzea_inventory:GetItemCount(6, 'black_money')") - dirty0 == res.cash and 300 <= res.cash <= 600, 'argent du dealer pris (30 à 60 %)')
    check(ev("T.GetHeat('R6')") > 0, f"chaleur du braqueur ({ev(chr(84) + '.GetHeat(' + repr('R6') + ')'):.1f})")
    lastmsg = ev("T.messages['G3'][#T.messages['G3']].text")
    check('dépouiller' in lastmsg, f'le groupe est prévenu du résultat (« {lastmsg} »)')
    ok, why = call(6, 'dealer:robStart', gdealer)
    check(ok is False, f'pas deux braquages de suite ({why})')
    # dealer personnel du joueur 1 : délai du braqueur, puis fuite
    ex(f"SIM.move(6, 114.2, -1960.6, 20.9)")
    ok, why = call(6, 'dealer:robStart', dealer)
    check(ok is False, f'délai entre deux braquages pour le même joueur ({why})')
    run(int(ev('Config.Dealers.robbery.robberCooldownMinutes')) * 60000 + 1000)
    ex(f"T.dealers[{dealer}].cash = 2000 T.RobOutcome = function() return 'flee' end")
    ok, r = call(6, 'dealer:robStart', dealer)
    check(ok is True, 'dealer personnel : braquage possible après le délai')
    run(int(r.seconds * 1000))
    ok, res = call(6, 'dealer:robFinish', r.token)
    check(ok is True and res.outcome == 'flee' and res.units == 0 and 200 <= res.cash <= 500, f'il s\'enfuit : argent seulement ({res.cash if ok else "?"} $)')
    ex("T.RobOutcome = T.__RobOutcome")
    # probabilités selon la fidélité
    lo = ev("function() local n = {give=0,flee=0,resist=0} for i = 1, 1000 do local o = T.RobOutcome({ loyalty = 0 }, i / 1000) n[o] = n[o] + 1 end return n end")()
    hi = ev("function() local n = {give=0,flee=0,resist=0} for i = 1, 1000 do local o = T.RobOutcome({ loyalty = 1 }, i / 1000) n[o] = n[o] + 1 end return n end")()
    check(hi['give'] < lo['give'] and hi['resist'] > lo['resist'],
          f"fidélité 0 : cède {lo['give'] / 10:.0f} %, fuit {lo['flee'] / 10:.0f} %, refuse {lo['resist'] / 10:.0f} % · fidélité 1 : {hi['give'] / 10:.0f} / {hi['flee'] / 10:.0f} / {hi['resist'] / 10:.0f} %")

    print('— persistance après redémarrage')
    ex("TriggerEvent('onResourceStop', 'elyzea_trafic')")
    lua2 = make_runtime(dbpath)
    lua2.eval('function() SIM.run(10) end')()
    G2 = lua2.globals()
    check(lua2.eval("T.PropByType('motel_pinkcage') ~= nil"), 'propriété rechargée')
    check(lua2.eval('U.count(T.stations)') == ev('U.count(T.stations)'), 'postes rechargés')
    check(lua2.eval('U.count(T.dealers)') == 2, 'dealers rechargés (personnel + groupe)')
    check(lua2.eval(f"U.count(T.clients['{owner}'])") == ev(f"U.count(T.clients['{owner}'])"), 'clients rechargés')
    lua2.execute("SIM.addPlayer(1, 'CID1', 1136.0, -989.5, 46.1) SIM.fire(1, 'trafic:hello')")
    check(lua2.eval(f"T.PriceOf('{owner}', '{o.strainKey}', 1)") == 60, 'prix fixé conservé')
    ok, info = lua2.eval("function() return SIM.call(1, 'biz:info', 'laverie_mirror') end")()
    check(ok is not False and ok is not None and ok.mine, f'commerce de blanchiment conservé ({info})')

    check(lua2.eval(f"T.dealers[{gdealer}].group") == 7, 'dealer du groupe rechargé avec son groupe')

    print('— ancienne base (sans la colonne du groupe)')
    old = os.path.join(tmp, 'old.db')
    c = sqlite3.connect(old)
    c.execute("CREATE TABLE sched_dealers (id INTEGER PRIMARY KEY AUTOINCREMENT, owner_identifier TEXT NOT NULL, npc_model TEXT NOT NULL, coords TEXT NOT NULL, "
              "heading FLOAT NOT NULL DEFAULT 0, commission_rate FLOAT NOT NULL DEFAULT 0.25, stock_json TEXT, cash_earned INT NOT NULL DEFAULT 0, "
              "loyalty FLOAT NOT NULL DEFAULT 0.5, is_active INT NOT NULL DEFAULT 1, spot TEXT NOT NULL DEFAULT '', created_at TIMESTAMP)")
    c.execute("INSERT INTO sched_dealers (owner_identifier, npc_model, coords, spot) VALUES ('X', 'g_m_y_famca_01', '{\"x\":1,\"y\":2,\"z\":3}', 'grove')")
    c.commit()
    c.close()
    lua3 = make_runtime(old)
    lua3.eval('function() SIM.run(10) end')()
    cols = [r[1] for r in sqlite3.connect(old).execute('PRAGMA table_info(sched_dealers)')]
    check('group_id' in cols and lua3.eval('U.count(T.dealers)') == 1, 'colonne group_id ajoutée, ancien dealer conservé (dealer personnel)')

    print()
    print(f'{COUNT[0] - len(FAILS)}/{COUNT[0]} vérifications OK')
    if FAILS:
        sys.exit(1)


if __name__ == '__main__':
    main()
