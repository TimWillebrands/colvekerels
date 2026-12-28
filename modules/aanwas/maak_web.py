#!/usr/bin/env python3
"""Writes modules/aanwas/groeiweb.tres, the growth web of the aanwas module.

The layout is computed: five rings of nodes run round the whole web, one sector
of them per class. The starts lie inside the first ring, the `meester`
nodes (keystones, which change a rule) on the last, among other nodes. Links
run along the rings and across from ring to ring, but not everywhere: which
ones is searched (search_links) so that nothing is a dead end or a lone thread
(any one link may go and everything still hangs together), no two links cross,
and a class's own masters lie EDGE points from its start. Going on along a ring
is as cheap as going deeper, so a player who has reached the edge can go wide.

The content is the tables below. After writing, the web can be edited in the
inspector; running this again OVERWRITES those edits.

    python3 modules/aanwas/maak_web.py

Positions are in book units (pixels at the book's normal zoom), y down, the
middle of the web at (0, 0).
"""
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "groeiweb.tres")

# The layout, in book units and degrees.
START_R = 175                       # the starts
RINGS = [280, 390, 500, 612, 726]   # the rings, from the inside
WAVE_R = 17                         # a ring sways this far in and out
JITTER = 7                          # and each node lies this far off, at random
EDGE = (10, 12)                     # points from a start to its own masters
LINKS_PER_NODE = 1.6                # at least; more is a tighter web
MOST_LINKS = 4                      # a node put back in touch has at most this many
SEED = 4                            # another seed, another web

# What each key says in the text of a node, so that a text is always exactly
# what the node gives. {p}: a signed percentage, {q}: a percentage whose sign
# turns "sneller" into "trager", {u}: a bare one, {n}: a signed count, {c}: a
# bare count, {s}: seconds. Docs: docs/spelontwerp.md, "Bonuses".
TEXTS = {
    "slag.schade": "{p} schade met de bal",
    "slag.kracht": "{p} balsnelheid",
    "slag.vol": "{p} balsnelheid bij een volle slag",
    "slag.opwinden": "{q} sneller opwinden",
    "slag.herstel": "{q} sneller herstellen na een slag",
    "slag.doorslag": "{u} minder snelheidsverlies bij doorboren",
    "slag.inslag": "{p} straal van de Boogslag",
    "slag.zuig": "Boogslag trekt geesten {u} harder aan",
    "slag.ketting": "Velt de bal een geest, dan zoekt hij de volgende, tot {c} keer",
    "slag.jacht": "Wie je velt, barst: {u} van zijn leven als schade binnen 3,5 meter",
    "slag.spreiding": "Ratelslag strooit {u} strakker",
    "slag.drieling": "Naast elke nieuwe bal gaan er {c} mee, elk op 60% kracht",
    "bal.vuur": "De bal zet in brand: {p} schade in 4 seconden",
    "bal.vorst": "De bal maakt geesten 2,5 seconden {u} trager",
    "bal.barn": "Bliksem springt van de bal naar {p1} meer",
    "ziel.voer": "Elke geest die je velt, geeft de dichtstbijzijnde hongerige toren {c} schot",
    "loop.snelheid": "{p} loopsnelheid",
    "loop.sprong": "{p} spronghoogte",
    "loop.dras": "{p} loopsnelheid in het veen",
    "loop.raap": "{p} bereik bij het oprapen van duiten",
    "loop.luchtsprong": "{c} extra sprong in de lucht",
    "loop.polsstok": "Polsstok: {u} hoger en {u} sneller weer klaar",
    "kunst.balrijden": "Drijfslag op je hurken: je rijdt mee op de bal",
    "kunst.meeslag": "{p} kracht met de meeslag",
    "knal.herladen": "{q} sneller nieuwe knallen",
    "knal.ladingen": "{n} knal",
    "tokkel.snelheid": "{p} snelheid op de tokkelbaan",
    "springplank.kracht": "{p} kracht van springplanken",
    "voer.waarde": "{p} schoten uit elke bal die je voert",
    "voer.ver": "Voeren telt {u} verder",
    "voer.delen": "{u} van wat je voert, gaat ook naar torens binnen 8 meter",
    "voer.gloei": "Na een verre raak werkt de toren {s} lang 50% sneller",
    "voer.rondje": "Voeren maakt kolvers binnen 12 meter 6 seconden lang {u} sneller",
    "toren.vang": "{p} vangbereik van je torens",
    "toren.lading": "{p} lading in je torens",
    "toren.nood": "Je lege torens werken door op {u} snelheid",
    "toren.meesterstuk": "{p} schade door de toren die je het laatst bouwde",
    "molen.tempo": "{q} snellere kolfmolens",
    "bouw.korting": "{m} torenkosten",
    "bouw.tempo": "{q} sneller torens bouwen",
    "bouw.toren_schade": "{p} torenschade",
    "bouw.toren_bereik": "{p} torenbereik",
    "bouw.toren_tempo": "{p} vuursnelheid van torens",
    "bouwsel.korting": "{m} kosten van bouwstukken",
    "bouwsel.bereik": "Bouwstukken {u} verder plaatsen",
}

# One node: (id, label, mods, shows). Its text follows from its mods, in the
# order they stand here. `shows` is what the node changes on the doll of
# whoever takes it, by the names of `trimmings` (1: worn) and `accents` (a limb
# that much thicker or leaner) on modules/kolvers/figuren/pop.tscn. A start is
# given, not taken, and shows nothing.
#
# `prev`, `mid` and `next` are the three themes of a class, each from the inside
# out: the fourth is groot and the last the meester. `prev` lies toward the
# class before, `next` toward the class after. `wide` fills up the outer
# rings between them. SLOTS says where each lands.
GROOT_AT = 3
ARMS = [
    {
        "class": "mepper", "angle": -90,
        "start": ("eerste_klap", "Eerste klap", {"slag.schade": 0.05}),
        "prev": [
            ("smidsvuur", "Smidsvuur", {"slag.kracht": 0.08}, {"schort": 1, "romp": 0.04}),
            ("zware_kop", "Zware kop", {"slag.schade": 0.12}, {"handen": 0.12}),
            ("eelt", "Eelt op de ziel", {"slag.opwinden": 0.1}, {"lapje": 1, "handen": 0.06}),
            ("volle_zwaai", "Volle zwaai", {"slag.vol": 0.25}, {"epauletten": 1, "armen": 0.08}),
            ("hete_adem", "Hete adem", {"slag.schade": 0.12}, {"kniestuk": 1, "romp": 0.05}),
            ("overdruk", "Overdruk", {"slag.vol": 0.15}, {"beenriem": 1, "armen": 0.06}),
            ("stoommoker", "Stoommoker", {"slag.schade": 0.8, "slag.opwinden": -0.3}, {"ketel": 1, "armen": 0.1}),
        ],
        "mid": [
            ("vaste_hand", "Vaste hand", {"slag.schade": 0.08}, {"elleboog": 1, "armen": 0.08}),
            ("kegelaar", "Kegelaar", {"slag.doorslag": 0.15}, {"lint": 1, "benen": 0.04}),
            ("losse_pols", "Losse pols", {"slag.opwinden": 0.12}, {"handen": 0.12}),
            ("tweede_natuur", "Tweede natuur", {"slag.herstel": 0.25}, {"kaphandschoen": 1, "handen": 0.06}),
            ("voorraad_ballen", "Zakken vol klei", {"slag.schade": 0.1}, {"beenriem": 1, "romp": 0.05}),
            ("nog_een", "Nog eentje dan", {"slag.herstel": 0.12}, {"kwast": 1, "armen": 0.04}),
            ("tel_tot_drie", "Tel tot drie", {"slag.kracht": 0.08}, {"kniestuk": 1, "armen": 0.05}),
            ("drieling", "Drieling", {"slag.drieling": 2, "slag.herstel": -0.2}, {"kogelrek": 1, "romp": 0.05}),
        ],
        "next": [
            ("aanloop", "Aanloopje", {"slag.kracht": 0.05, "loop.snelheid": 0.05}, {"kniestuk": 1, "benen": -0.04}),
            ("dwars_erdoor", "Dwars erdoor", {"slag.doorslag": 0.2}, {"armen": 0.08}),
            ("plof", "Plof", {"slag.inslag": 0.15}, {"lapje": 1, "romp": 0.05}),
            ("kanonskogel", "Kanonskogel", {"slag.zuig": 0.5, "slag.inslag": 0.15}, {"bandelier": 1, "romp": 0.05}),
            ("alle_negen", "Alle negen", {"slag.schade": 0.1}, {"lint": 1, "armen": 0.05}),
            ("lange_baan", "Op de lange baan", {"slag.kracht": 0.08, "slag.doorslag": 0.1}, {"elleboog": 1, "armen": 0.04}),
            ("kettingslag", "Kettingslag", {"slag.ketting": 3, "slag.schade": -0.15}, {"ketting": 1, "romp": 0.06}),
        ],
        "wide": [
            ("spierballen", "Spierballen", {"slag.schade": 0.08, "slag.kracht": 0.04}, {"elleboog": 1, "armen": 0.05}),
            ("tweede_ontbijt", "Tweede ontbijt", {"slag.vol": 0.12}, {"gordel": 1, "romp": 0.06}),
            ("grote_bek", "Grote bek", {"slag.inslag": 0.15}, {"lint": 1, "armen": 0.04}),
            ("rondhouw", "Rondhouw", {"slag.herstel": 0.12, "slag.kracht": 0.05}, {"kwast": 1, "handen": 0.05}),
            ("geen_genade", "Geen genade, wel excuses", {"slag.schade": 0.12}, {"lapje": 1, "handen": 0.05}),
        ],
    },
    {
        "class": "bezweerder", "angle": -18,
        "start": ("eerste_fluistering", "Eerste fluistering", {"bal.vuur": 0.05}),
        "prev": [
            ("lopend_vuurtje", "Lopend vuurtje", {"bal.vuur": 0.1}, {"lint": 1, "handen": 0.05}),
            ("zwavelstok", "Zwavelstok", {"bal.vuur": 0.05, "slag.schade": 0.06}, {"kwast": 1, "armen": 0.04}),
            ("heet_hangijzer", "Heet hangijzer", {"bal.vuur": 0.12}, {"schort": 1, "handen": 0.06}),
            ("elmsvuur", "Sint-Elmsvuur", {"bal.vuur": 0.3}, {"vuurpot": 1, "armen": 0.05}),
            ("wolfsuur", "Wolfsuur", {"slag.schade": 0.1}, {"veer": 1, "romp": 0.05}),
            ("horen_en_zien", "Horen en zien", {"slag.kracht": 0.08}, {"beenriem": 1, "armen": 0.05}),
            ("wilde_jacht", "Wilde Jacht", {"slag.jacht": 0.4, "slag.herstel": -0.15}, {"gewei": 1, "romp": 0.05}),
        ],
        "mid": [
            ("kaarsvet", "Kaarsvet", {"bal.vuur": 0.1}, {"lapje": 1, "armen": -0.04}),
            ("kippenvel", "Kippenvel", {"bal.vorst": 0.06}, {"veer": 1, "handen": 0.05}),
            ("wrijfdoek", "Wrijfdoek", {"slag.herstel": 0.08}, {"kwast": 1, "handen": 0.05}),
            ("barnsteenkoorts", "Barnsteenkoorts", {"bal.barn": 1}, {"amulet": 1, "romp": -0.04}),
            ("koude_kermis", "Koude kermis", {"bal.vorst": 0.08}, {"sjaal": 1, "benen": -0.04}),
            ("vagevuur", "Vagevuurtje", {"bal.vuur": 0.12}, {"elleboog": 1, "armen": 0.05}),
            ("korte_preek", "Korte preek", {"slag.opwinden": 0.12}, {"lint": 1, "handen": 0.05}),
            ("drie_heren", "Drie Heren", {"bal.vuur": 0.4, "bal.vorst": 0.25, "bal.barn": 2, "slag.schade": -0.25}, {"kandelaar": 1, "romp": 0.04}),
        ],
        "next": [
            ("nachtvorst", "Nachtvorst", {"bal.vorst": 0.08}, {"sjaal": 1, "benen": -0.04}),
            ("dwaalgids", "Dwaalgids", {"loop.dras": 0.25, "loop.snelheid": 0.04}, {"kniestuk": 1, "benen": -0.05}),
            ("ijskoud", "IJskoud", {"bal.vorst": 0.08}, {"veer": 1, "handen": 0.05}),
            ("winterkoning", "Winterkoning", {"bal.vorst": 0.2}, {"ijskraag": 1, "romp": 0.05}),
            ("lange_adem", "Lange adem", {"slag.schade": 0.1}, {"lapje": 1, "romp": 0.05}),
            ("kleine_letters", "Kleine letters", {"slag.herstel": 0.1}, {"gordel": 1, "handen": 0.05}),
            ("zielbinder", "Zielbinder", {"ziel.voer": 1, "slag.schade": -0.1}, {"zielenkooi": 1, "armen": -0.05}),
        ],
        "wide": [
            ("roetvegen", "Roetvegen", {"bal.vuur": 0.12}, {"kniestuk": 1, "handen": 0.04}),
            ("koud_kunstje", "Koud kunstje", {"bal.vorst": 0.08}, {"beenriem": 1, "benen": -0.04}),
            ("boze_oog", "Het boze oog", {"slag.schade": 0.08, "bal.vorst": 0.04}, {"kwast": 1, "romp": -0.04}),
            ("nagelbijter", "Nagelbijter", {"bal.vuur": 0.08, "slag.herstel": 0.08}, {"lint": 1, "handen": 0.05}),
            ("mompelen", "Binnensmonds", {"slag.opwinden": 0.12}, {"elleboog": 1, "armen": -0.04}),
        ],
    },
    {
        "class": "hardrijder", "angle": 54,
        "start": ("ijsbaan", "IJsbaan", {"loop.snelheid": 0.05}),
        "prev": [
            ("trippen", "Trippen onder", {"loop.dras": 0.25}, {"kniestuk": 1, "benen": -0.05}),
            ("wijde_streek", "Wijde streek", {"loop.snelheid": 0.06}, {"sjaal": 1, "benen": -0.04}),
            ("slootjespringer", "Slootjespringer", {"loop.polsstok": 0.15}, {"beenriem": 1, "armen": 0.05}),
            ("fierljepper", "Fierljepper", {"loop.polsstok": 0.35}, {"touwrol": 1, "armen": 0.06}),
            ("wadloper", "Wadloper", {"loop.dras": 0.5}, {"waadlaarzen": 1, "benen": -0.04}),
            ("lange_halen", "Lange halen", {"loop.snelheid": 0.07}, {"lint": 1, "benen": -0.06}),
            ("zevenmijls", "Zevenmijls", {"loop.snelheid": 0.25, "loop.polsstok": 0.5, "knal.ladingen": -1}, {"zevenmijlslaarzen": 1, "benen": -0.05}),
        ],
        "mid": [
            ("rappe_benen", "Rappe benen", {"loop.snelheid": 0.06}, {"beenriem": 1, "benen": -0.06}),
            ("klompen_uit", "Klompen uit", {"loop.sprong": 0.12}, {"lint": 1, "benen": -0.06}),
            ("kruitzak", "Kruitzak", {"knal.herladen": 0.15}, {"gordel": 1, "romp": -0.05}),
            ("elfstedenbenen", "Elfstedenbenen", {"loop.snelheid": 0.15}, {"schaatsen": 1, "benen": -0.05}),
            ("bokkesprong", "Bokkesprong", {"loop.sprong": 0.12}, {"kniestuk": 1, "benen": -0.04}),
            ("kort_lontje", "Kort lontje", {"knal.herladen": 0.2}, {"kwast": 1, "romp": -0.05}),
            ("vogelvrij", "Vogelvrij", {"loop.sprong": 0.12}, {"veer": 1, "armen": -0.06}),
            ("luchtsprong", "Luchtsprong", {"loop.luchtsprong": 1, "slag.schade": -0.1}, {"vleugels": 1, "romp": -0.05}),
        ],
        "next": [
            ("raapnet", "Raapnet", {"loop.raap": 0.4}, {"gordel": 1, "handen": 0.05}),
            ("gesmeerde_katrol", "Gesmeerde katrol", {"tokkel.snelheid": 0.25}, {"elleboog": 1, "armen": -0.05}),
            ("rugwind", "Rugwind", {"loop.snelheid": 0.06}, {"sjaal": 1, "benen": -0.04}),
            ("kermisvlucht", "Kermisvlucht", {"springplank.kracht": 0.35, "tokkel.snelheid": 0.25}, {"medaille": 1, "romp": -0.05}),
            ("scherpe_bocht", "Scherpe bocht", {"slag.kracht": 0.08}, {"lapje": 1, "armen": 0.05}),
            ("evenwicht", "Evenwicht is burgerlijk", {"loop.snelheid": 0.07}, {"kniestuk": 1, "benen": -0.05}),
            ("balrijder", "Balrijder", {"kunst.balrijden": 1, "slag.kracht": 0.15}, {"zeiljas": 1, "benen": -0.05}),
        ],
        "wide": [
            ("tegenwind", "Tegenwind is voor anderen", {"loop.snelheid": 0.06}, {"elleboog": 1, "benen": -0.05}),
            ("vuurpijl", "Vuurpijl", {"knal.herladen": 0.15}, {"lapje": 1, "romp": -0.04}),
            ("stuiterbal", "Stuiterbal", {"springplank.kracht": 0.2, "loop.sprong": 0.06}, {"gordel": 1, "benen": -0.05}),
            ("sluiproute", "Sluiproute", {"loop.dras": 0.3, "loop.snelheid": 0.03}, {"beenriem": 1, "benen": -0.04}),
            ("lange_stok", "Wie heeft de langste", {"loop.polsstok": 0.2}, {"kwast": 1, "armen": 0.05}),
        ],
    },
    {
        "class": "foerier", "angle": 126,
        "start": ("eerste_rondje", "Eerste rondje", {"voer.waarde": 0.1}),
        "prev": [
            ("loopjongen", "Loopjongen", {"loop.snelheid": 0.06}, {"lint": 1, "benen": -0.05}),
            ("volle_kruik", "Volle kruik", {"voer.waarde": 0.15}, {"schort": 1, "romp": 0.05}),
            ("dienblad", "Dienblad in de lucht", {"loop.sprong": 0.1}, {"elleboog": 1, "armen": 0.05}),
            ("handje_helpen", "Handje helpen", {"kunst.meeslag": 0.5}, {"kruiken": 1, "handen": 0.1}),
            ("fooienpot", "Fooienpot", {"loop.raap": 0.4}, {"gordel": 1, "romp": 0.05}),
            ("vaste_klant", "Vaste klant", {"loop.snelheid": 0.07}, {"lapje": 1, "romp": 0.06}),
            ("rondje_van_de_zaak", "Rondje van de Zaak", {"voer.rondje": 0.3, "voer.waarde": 0.25}, {"tonrug": 1, "romp": 0.08}),
        ],
        "mid": [
            ("zware_kost", "Zware kost", {"voer.waarde": 0.15}, {"schort": 1, "romp": 0.05}),
            ("verre_oom", "Verre oom", {"voer.ver": 0.1}, {"sjaal": 1, "armen": 0.04}),
            ("mikpunt", "Mikpunt", {"slag.kracht": 0.08}, {"lapje": 1, "armen": 0.05}),
            ("postkoets", "Postkoets", {"voer.ver": 0.3}, {"posthoorn": 1, "romp": 0.05}),
            ("dubbele_boterham", "Dubbele boterham", {"voer.waarde": 0.2}, {"beenriem": 1, "romp": 0.06}),
            ("gloeiwijn", "Gloeiwijn", {"voer.gloei": 3}, {"kwast": 1, "handen": 0.05}),
            ("strakke_lijn", "Strakke lijn", {"slag.kracht": 0.1}, {"elleboog": 1, "armen": 0.05}),
            ("kanonnenvoer", "Kanonnenvoer", {"voer.gloei": 8, "voer.waarde": 0.5, "slag.schade": -0.2}, {"kanonloop": 1, "armen": 0.08}),
        ],
        "next": [
            ("ruime_mouw", "Ruime mouw", {"toren.vang": 0.2}, {"elleboog": 1, "armen": 0.06}),
            ("gulle_gever", "Gulle gever", {"voer.delen": 0.1}, {"lint": 1, "handen": 0.06}),
            ("grote_maag", "Grote maag", {"toren.lading": 0.15}, {"gordel": 1, "romp": 0.08}),
            ("eerlijk_delen", "Eerlijk delen", {"voer.delen": 0.3}, {"broodmand": 1, "romp": 0.05}),
            ("fuik", "Fuik", {"toren.vang": 0.25}, {"kniestuk": 1, "armen": 0.05}),
            ("provisiekast", "Provisiekast", {"toren.lading": 0.2}, {"schort": 1, "romp": 0.06}),
            ("vangnet", "Vangnet", {"toren.vang": 1.0, "voer.delen": 0.25, "slag.kracht": -0.1}, {"vangnet": 1, "handen": 0.06}),
        ],
        "wide": [
            ("dubbel_tellen", "Dubbel tellen", {"voer.waarde": 0.15}, {"lint": 1, "handen": 0.05}),
            ("restjesdag", "Restjesdag", {"voer.delen": 0.12}, {"lapje": 1, "romp": 0.06}),
            ("verlengde_arm", "Verlengde arm der spijs", {"voer.ver": 0.12}, {"kniestuk": 1, "armen": 0.05}),
            ("bodemloos", "Bodemloos", {"toren.lading": 0.2}, {"beenriem": 1, "romp": 0.07}),
            ("vetrand", "Eerlijk vetrandje", {"voer.waarde": 0.12, "loop.snelheid": 0.04}, {"kwast": 1, "romp": 0.06}),
        ],
    },
    {
        "class": "bouwkundige", "angle": 198,
        "start": ("tekentafel", "Tekentafel", {"bouw.korting": 0.05}),
        "prev": [
            ("lichte_planken", "Lichte planken", {"bouwsel.korting": 0.1}, {"elleboog": 1, "armen": 0.05}),
            ("vlonderwerk", "Vlonderwerk", {"bouwsel.bereik": 0.2}, {"schort": 1, "romp": 0.04}),
            ("diepe_zakken", "Diepe zakken", {"toren.lading": 0.15}, {"beenriem": 1, "romp": 0.05}),
            ("lange_arm", "Lange arm", {"bouwsel.bereik": 0.5, "bouwsel.korting": 0.1}, {"meetlat": 1, "armen": 0.05}),
            ("reservedelen", "Reservedelen", {"toren.lading": 0.2}, {"gordel": 1, "romp": 0.05}),
            ("olie", "Olie in de raderen", {"molen.tempo": 0.2}, {"lapje": 1, "handen": 0.06}),
            ("noodrantsoen", "Noodrantsoen", {"toren.nood": 0.4, "toren.lading": -0.2}, {"mars": 1, "benen": 0.06}),
        ],
        "mid": [
            ("vlijt", "Vlijt", {"bouw.tempo": 0.2}, {"gordel": 1, "handen": 0.05}),
            ("vereelte_duim", "Vereelte duim", {"bouw.toren_schade": 0.08}, {"kniestuk": 1, "handen": 0.12}),
            ("scherp_gesteld", "Scherp gesteld", {"bouw.toren_tempo": 0.08}, {"planrol": 1, "armen": 0.04}),
            ("meesterhand", "Meesterhand", {"bouw.toren_schade": 0.2}, {"gildeketen": 1, "handen": 0.08}),
            ("zuinig", "Zuinig met andermans geld", {"bouw.korting": 0.08}, {"kwast": 1, "romp": 0.05}),
            ("waterpas", "Bijna waterpas", {"bouw.toren_schade": 0.1}, {"lapje": 1, "armen": 0.05}),
            ("handtekening", "Handtekening", {"bouw.toren_tempo": 0.1}, {"lint": 1, "handen": 0.05}),
            ("meesterstuk", "Meesterstuk", {"toren.meesterstuk": 1.0, "bouw.toren_schade": -0.15}, {"gereedschap": 1, "armen": 0.08}),
        ],
        "next": [
            ("hoge_kijk", "Hoge kijk", {"bouw.toren_bereik": 0.08}, {"sjaal": 1, "romp": 0.04}),
            ("steigerbouw", "Steigerbouw", {"bouw.tempo": 0.2}, {"beenriem": 1, "benen": 0.05}),
            ("dikke_muren", "Dikke muren", {"toren.vang": 0.2}, {"kniestuk": 1, "romp": 0.06}),
            ("koopmansgeest", "Koopmansgeest", {"bouw.korting": 0.15}, {"buidel": 1, "romp": 0.08}),
            ("schietgat", "Schietgat", {"bouw.toren_schade": 0.1}, {"elleboog": 1, "armen": 0.05}),
            ("weergang", "Weergang", {"bouw.toren_bereik": 0.1}, {"lapje": 1, "romp": 0.05}),
            ("vestingbouwer", "Vestingbouwer", {"bouw.toren_bereik": 0.35, "bouw.toren_schade": 0.15, "bouw.tempo": -0.5}, {"kantelen": 1, "romp": 0.1}),
        ],
        "wide": [
            ("spijkers", "Spijkers met koppen", {"bouw.toren_schade": 0.1}, {"lapje": 1, "handen": 0.05}),
            ("onder_de_tap", "Onder de korenmaat", {"bouw.korting": 0.08}, {"lint": 1, "romp": 0.05}),
            ("vetpot", "Vetpot", {"molen.tempo": 0.2}, {"kwast": 1, "handen": 0.05}),
            ("tijdelijk", "Tijdelijk, dus voor eeuwig", {"bouwsel.korting": 0.1, "bouwsel.bereik": 0.15}, {"kniestuk": 1, "armen": 0.05}),
            ("derde_verdieping", "Derde verdieping", {"bouw.toren_bereik": 0.1}, {"elleboog": 1, "romp": 0.05}),
        ],
    },
]

# Two nodes on the border of arm i and arm i + 1 (the next one clockwise).
BRIDGES = [
    [("gloeiende_moker", "Gloeiende moker", {"slag.schade": 0.06, "bal.vuur": 0.06}, {"schort": 1, "armen": 0.05}),
     ("kruitdamp", "Kruitdamp", {"knal.herladen": 0.12}, {"lint": 1, "handen": 0.05})],
    [("spookrijder", "Spookrijder", {"loop.snelheid": 0.05, "bal.vorst": 0.05}, {"lapje": 1, "benen": -0.05}),
     ("nachtbraker", "Nachtbraker", {"loop.sprong": 0.1}, {"kwast": 1, "benen": -0.05})],
    [("bestelronde", "Bestelronde", {"loop.snelheid": 0.05, "voer.ver": 0.08}, {"beenriem": 1, "benen": -0.04}),
     ("veerpont", "Veerpont", {"loop.polsstok": 0.15}, {"kniestuk": 1, "armen": 0.05})],
    [("kruiwagen", "Kruiwagen", {"loop.snelheid": 0.05, "bouwsel.korting": 0.08}, {"lapje": 1, "armen": 0.05}),
     ("kantine", "Kantine", {"voer.waarde": 0.1, "bouw.tempo": 0.1}, {"kwast": 1, "romp": 0.05})],
    [("aambeeld", "Aambeeld", {"bouw.tempo": 0.15, "slag.opwinden": 0.05}, {"schort": 1, "armen": 0.05}),
     ("hamerslag", "Hamerslag", {"slag.schade": 0.08, "bouw.toren_schade": 0.05}, {"elleboog": 1, "armen": 0.06})],
]

# A class without a sector of its own: its start lies on the border after an arm
# and leads to the first nodes on both sides. It has no masters of its own, and
# no way from it to one is shorter than its neighbours' ways.
GUESTS = [
    {"class": "ratelaar", "after": 4, "start": ("knikkerzak", "Knikkerzak", {"slag.schade": 0.03, "slag.spreiding": 0.15})},
]

# Which node stands where: per ring, from the class before to the class after.
SLOTS = [
    ["prev0", "mid0", "next0"],
    ["prev1", "mid1", "mid2", "next1", "border0"],
    ["prev2", "prev3", "mid4", "next3", "next2", "border1"],
    ["prev4", "wide0", "mid3", "mid5", "wide1", "next4", "wide2"],
    ["prev5", "prev6", "mid6", "mid7", "wide3", "next6", "next5", "wide4"],
]

nodes = []  # dicts in the order they are written
by_id = {}


def polar(radius, degrees):
    a = math.radians(degrees)
    return (round(radius * math.cos(a)), round(radius * math.sin(a)))


def percent(value):
    return "%d%%" % round(abs(value) * 100)


def words(mods):
    """Exactly what `mods` gives, in the player's words."""
    said = []
    for key, value in mods.items():
        text = TEXTS[key]
        sign = "+" if value > 0 else "−"
        if "{q}" in text and value < 0:
            text = text.replace("sneller", "trager")
        said.append(text.format(
            p=sign + percent(value), q=percent(value), u=percent(value),
            m=("−" if value > 0 else "+") + percent(value), n="%s%d" % (sign, abs(value)), c="%d" % value,
            s="%d seconden" % value, p1="één geest" if value == 1 else "%d geesten" % value))
    return "  ·  ".join(said)


def add(entry, pos, size="klein", start_for="", links=()):
    node_id, label, mods, *rest = entry
    shows = rest[0] if rest else {}
    assert bool(shows) != (size == "start"), "a node taken shows something, a start does not: " + node_id
    assert node_id not in by_id, "id used twice: " + node_id
    said = words(mods)
    node = {"id": node_id, "label": label, "description": "Startbonus  ·  " + said if size == "start" else said,
            "mods": mods, "shows": shows, "pos": pos, "links": list(links), "size": size, "start_for": start_for}
    nodes.append(node)
    by_id[node_id] = node
    return node_id


dice = random.Random(SEED)
starts = []
rings = [[] for _ in RINGS]   # per ring: its ids, clockwise
branches = []                 # per arm: {"prev": [ids], "mid": [ids], "next": [ids]}
sector = 360.0 / len(ARMS)
for index, arm in enumerate(ARMS):
    starts.append(add(arm["start"], polar(START_R, arm["angle"]), "start", arm["class"]))
    branches.append({name: [entry[0] for entry in arm[name]] for name in ("prev", "mid", "next")})
    themes = dict(arm, border=BRIDGES[index])
    placed = 0
    for ring, slots in enumerate(SLOTS):
        for at, slot in enumerate(slots):
            theme, place = slot[:-1], int(slot[-1])
            entry = themes[theme][place]
            size = "klein"
            if theme in ("prev", "mid", "next"):
                size = "meester" if entry is themes[theme][-1] else "groot" if place == GROOT_AT else "klein"
            turn = arm["angle"] + sector * ((at + 0.5) / len(slots) - 0.5)
            wave = WAVE_R * math.sin(math.radians(turn * 7 + ring * 80))
            x, y = polar(RINGS[ring] + wave, turn)
            rings[ring].append(add(entry, (x + dice.randint(-JITTER, JITTER), y + dice.randint(-JITTER, JITTER)), size))
            placed += 1
    assert placed == sum(len(arm[name]) for name in ("prev", "mid", "next", "wide")) + len(BRIDGES[index])


# --- links ----------------------------------------------------------------

def crosses(a, b, c, d):
    """Whether the lines a-b and c-d cross, given as ids."""
    if len({a, b, c, d}) < 4:
        return False
    a, b, c, d = (by_id[i]["pos"] for i in (a, b, c, d))
    side = lambda p, q, s: (q[0] - p[0]) * (s[1] - p[1]) - (q[1] - p[1]) * (s[0] - p[0])
    return side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0


def candidates():
    """Every link there could be: along the rings and across, none crossing."""
    found = [(ring[i - 1], ring[i]) for ring in rings for i in range(len(ring))]
    across = [(a, b) for inner, outer in zip(rings, rings[1:]) for a in inner for b in outer]
    across.sort(key=lambda link: math.dist(by_id[link[0]]["pos"], by_id[link[1]]["pos"]))
    for link in across:
        if math.dist(by_id[link[0]]["pos"], by_id[link[1]]["pos"]) < 165 and not any(crosses(*link, *other) for other in found):
            found.append(link)
    return found


def walk(neighbours, origin):
    """Points to every node from here; nobody walks through a start."""
    away, todo = {origin: 0}, [origin]
    for here in todo:
        for other in sorted(neighbours[here]):
            if other not in away and by_id[other]["size"] != "start":
                away[other] = away[here] + 1
                todo.append(other)
    return away


def around(links):
    found = {n["id"]: set() for n in nodes}
    for a, b in links:
        found[a].add(b)
        found[b].add(a)
    return found


def threads(links):
    """Links that are the only way to something, by a depth-first walk."""
    near, order, low, found = around(links), {}, {}, []

    def visit(here, parent):
        order[here] = low[here] = len(order)
        for other in sorted(near[here]):
            if other == parent:
                continue
            if other in order:
                low[here] = min(low[here], order[other])
            else:
                visit(other, here)
                low[here] = min(low[here], low[other])
                if low[other] > order[here]:
                    found.append((here, other))
    visit(links[0][0], None)
    return found, len(order)


def search_links():
    """Begins with every link, cuts the ones that make a way to a master too
    short, and then puts back whatever does no harm: so the ways that became
    very long come down again."""
    given = [(start, branches[i][name][0]) for i, start in enumerate(starts) for name in ("prev", "mid", "next")]
    everything = candidates()
    masters = [[branch[-1] for branch in made.values()] for made in branches]
    every_master = [m for own in masters for m in own]
    ring_of = {i: at for at, ring in enumerate(rings) for i in ring}
    for attempt in range(400):
        links = list(everything)
        stuck = False
        while not stuck:
            near = around(links + given)
            short = []
            for start in starts:
                away = walk(near, start)
                for master in every_master:
                    here = master
                    if away[master] >= EDGE[0]:
                        continue
                    while away[here] > 1:
                        back = dice.choice(sorted(o for o in near[here] if away.get(o, 99) == away[here] - 1))
                        short.append((here, back))
                        here = back
            if not short:
                break
            # Cross-links first: the rings are the roads around.
            short.sort(key=lambda link: (ring_of[link[0]] == ring_of[link[1]]) + dice.random() * 1.3)
            stuck = True
            for a, b in short:
                rest = [link for link in links if set(link) != {a, b}]
                loose, reached = threads(rest)
                if not loose and reached == len(nodes) - len(starts):
                    links, stuck = rest, False
                    break
        if stuck:
            continue
        cut = [link for link in everything if link not in links]
        dice.shuffle(cut)
        for link in cut:
            near = around(links + given)
            if max(len(near[end]) for end in link) >= MOST_LINKS:
                continue
            near[link[0]].add(link[1])
            near[link[1]].add(link[0])
            if all(away[m] >= EDGE[0] for away in (walk(near, start) for start in starts) for m in every_master):
                links.append(link)
        if len(links) < LINKS_PER_NODE * (len(nodes) - len(starts)):
            continue
        near = around(links + given)
        if all(EDGE[0] <= walk(near, start)[m] <= EDGE[1] for start, own in zip(starts, masters) for m in own):
            return given + links
    raise SystemExit("no web found: loosen EDGE or LINKS_PER_NODE, or try another SEED")


for a, b in search_links():
    by_id[b]["links"].append(a)

for guest in GUESTS:
    before, after = branches[guest["after"]], branches[(guest["after"] + 1) % len(ARMS)]
    start = add(guest["start"], polar(START_R, ARMS[guest["after"]]["angle"] + sector / 2), "start", guest["class"])
    for first in (before["next"][0], after["prev"][0]):
        by_id[first]["links"].append(start)


# --- checks ---------------------------------------------------------------

closest = min(math.dist(a["pos"], b["pos"]) for i, a in enumerate(nodes) for b in nodes[i + 1:])
assert closest >= 70, "two nodes are only %.0f apart" % closest
neighbours = around([(n["id"], other) for n in nodes for other in n["links"]])
for arm, made in zip(ARMS, branches):
    away = walk(neighbours, arm["start"][0])
    assert len(away) == len(nodes) - len(ARMS) - len(GUESTS) + 1, "not every node can be reached from " + arm["class"]
    print("%-12s %s" % (arm["class"], ", ".join("%s %d" % (ids[-1], away[ids[-1]]) for ids in made.values())))
for guest in GUESTS:
    away = walk(neighbours, guest["start"][0])
    assert all(away[made[-1]] >= EDGE[0] for ids in branches for made in ids.values()), "too short a way from " + guest["class"]
# What a groot or a meester node lets its player wear, nothing else does.
for n in nodes:
    if n["size"] in ("groot", "meester"):
        others = set().union(*(o["shows"] for o in nodes if o is not n))
        assert set(n["shows"]) - others, "nothing of its own to wear: " + n["id"]
given = [tuple(sorted({k for i in ids for k in by_id[i]["mods"]})) for made in branches for ids in made.values()]
assert len(set(given)) == len(given), "two branches give the same"


# --- writing --------------------------------------------------------------

def text(value):
    return '"%s"' % value.replace("\\", "\\\\").replace('"', '\\"')


def number(value):
    return ("%.4f" % value).rstrip("0").rstrip(".") if value != int(value) else "%d.0" % value


lines = ['[gd_resource type="Resource" script_class="Groeiweb" format=3]', "",
         '[ext_resource type="Script" path="res://modules/aanwas/groeiweb.gd" id="1_web"]',
         '[ext_resource type="Script" path="res://modules/aanwas/webknoop.gd" id="2_knoop"]', ""]
for n in nodes:
    mods = ",\n".join("%s: %s" % (text(k), number(v)) for k, v in sorted(n["mods"].items()))
    shows = ",\n".join("%s: %s" % (text(k), number(v)) for k, v in sorted(n["shows"].items()))
    lines += [
        '[sub_resource type="Resource" id="Knoop_%s"]' % n["id"],
        "resource_name = %s" % text(n["label"]),
        'script = ExtResource("2_knoop")',
        "id = %s" % text(n["id"]),
        "label = %s" % text(n["label"]),
        "description = %s" % text(n["description"]),
        "mods = {\n%s\n}" % mods,
        "shows = Dictionary[String, float]({\n%s\n})" % shows,
        "position = Vector2(%d, %d)" % n["pos"],
        "links = PackedStringArray(%s)" % ", ".join(text(l) for l in n["links"]),
        "size = %s" % text(n["size"]),
        "start_for = %s" % text(n["start_for"]),
        "",
    ]
lines += ["[resource]", 'script = ExtResource("1_web")',
          'nodes = Array[ExtResource("2_knoop")]([%s])' % ", ".join('SubResource("Knoop_%s")' % n["id"] for n in nodes), ""]
with open(OUT, "w") as f:
    f.write("\n".join(lines))
sizes = [n["size"] for n in nodes]
print("wrote %s: %d nodes (%s), closest pair %.0f apart" % (
    OUT, len(nodes), ", ".join("%d %s" % (sizes.count(s), s) for s in ("klein", "groot", "meester", "start")), closest))
if __name__ == "__main__" and "--teksten" in os.sys.argv:
    for n in nodes:
        print("%-9s %-28s %s" % (n["size"], n["label"], n["description"]))
