# Torengolf: game design document

Dec 19, 2026

Live version with diagrams and reference images: https://claude.ai/artifact/KU7YuRmdRk8Wisg3opR396

### Title ideas

- **Colvekerels**: fun, because it is a real word from the Dutch Middle Ages.
- **Golfmakkers**: a bit more normie-friendly, closer to what indie games are usually called.

## The pitch

**Torengolf is a six-player co-op game where you defend a lantern-lit, steam-age Dutch town by playing golf at the sea.**

You are a *kolver*, a guild golfer of the dike army. The enemy comes in on the tide. You drive iron balls down its lanes to bowl it over, land those same balls in the doors of your towers to arm them, and blast-jump across the map to play the next ball where it lies.

The title is a three-way pun. In Dutch, *golf* means wave: the wave of water, the wave of enemies, and, to foreign ears, the sport. In this world the sport itself is called *kolf*.

|  |  |
| --- | --- |
| Players | 1 to 6, co-op, drop-in |
| Session | One town, nine waves, about 25 minutes |
| Camera | Third person with shooter-tight controls |
| Core verb | The stroke (*slag*): wind up and strike in under one second |
| Genre mix | Golf, tower defence, light factory logistics, class-based movement shooter |
| Progression | Per match only. Nothing carries over. |
| Look | Voxel diorama built entirely in code. Amber light on dusk blue. |
| Voertaal | *Diets*: Dutch that never took its later loanwords but did modernize |
| Engine (proposed) | Godot 4 |

### Three things no other game does

1. **Every stroke does two jobs.** The flight smashes through the lane. The landing feeds a tower, a relay or a teammate. The best shot does both.
2. **Your supply line is your firing line.** Windmills with club arms relay balls across the map. Route that traffic through the enemy and your logistics become your artillery.
3. **The town’s light is your health bar.** Every lit window is a household still dry. The diorama itself tells you how the match is going.

### One minute of play

The carillon plays the tune for a surf wave. The Mepper vents her boiler, sails over the harbour wall and lands on the mudflat. One full drive sends an iron ball through fourteen mud-walkers. It skips twice on the shallows and dies in the silt.

The Hardrijder is already skating toward it, laying a ribbon of ice. One tap sends the ball down the ribbon and through the door of a tower 90 metres back. The tower levels up and starts driving frozen balls down the same lane. Somewhere behind them, a teammate is flying across the lake, because someone hit him with a club and he asked for it.

## Design pillars

Five rules decide what gets built. A feature that serves fewer than two of them is cut.

1. **Elke slag telt dubbel** (every stroke counts twice). A shot has a flight and a landing, and both matter. We never add a weapon that is only a projectile.
2. **De aanvoer is de aanval** (the supply is the attack). Logistics are physical balls in the air above the battlefield. No invisible inventories, no menus that teleport resources.
3. **Vaart is alles** (momentum is everything). Balls, bodies and enemies obey one physics. Anything that launches a ball can launch a player.
4. **Samen sla je verder** (together you hit further). Powers combine in the world, mid-flight, where everyone can see and exploit them.
5. **Het licht blijft aan** (the light stays on). The diorama is the interface. Health, progress, danger and reward are read from the town itself: its windows, its water line, its bells.

### What Torengolf is not

- **Not a golf simulation.** No three-click meter, no club bag menu. A stroke never takes longer than one second.
- **Not a factory game.** Three raw materials, one power gauge, no ratio spreadsheets.
- **Not a grind.** Every class, map and item is available in the first match. Skill and knowledge are the only things you keep.

## World and story

**On 26 December 838 the sea came for the Low Countries, and in this world it was turned back.**

### The Turning

In our history the storm flood of 838 drowned much of the north-west. Here, legend says a herd-girl on the dike struck a stone into the throat of the flood with her crook, and the water turned. The event is **de Kering** (the Turning). Her stroke is **de Eerste Slag**.

The mound-dwellers who survived bound themselves into the first *waterschap*, a board that keeps the water out. Who keeps the water keeps the land. Over five centuries that board became the **Hoogheemraadschap der Lage Landen**, mastered wind, then peat-fired steam, then amber-force (*barnkracht*), and with them Europe.

Because the Low Countries led, their language never had to borrow. *Diets* is spoken at every court and counting-house from Lisbon to Novgorod. The old gods never left either: the map still marks *hof* and *steenkring* as holy places, and the sea-goddess Nehalennia is patron of dike and trade.

### Winter, 1338

The game opens on the five-hundredth feast of the Kering. The streets are late-medieval and crooked, in the manner of Anton Pieck, with steam grafted on. Copper pipes climb stepped gables. Every mill drives something. Lamplighters work the dusk, skaters work the canals, and a *koek-en-zopie* stall stands on every frozen corner.

Kolf is sport, rite and militia drill at once, because the land was saved by a stroke. Every town keeps a **kolfgilde**. In an emergency the guild is the dike army.

### The threat

The sea is rising again. Out on the Doggerbanken stands **de Glazen Berg**, a mountain of ice as clear as glass. It is weeping. With its meltwater comes **het Wassende** (the Rising): things of brine, fog and old folklore, driven by a hunger the dike-folk call **de Waterwolf**.

The quiet theme: five centuries of peat smoke warmed the sky that melts the mountain. Nobody in the game says so. Players feel it instead, because every sod of peat they dig for steam lowers their own land and lets the water in.

### The players

You are a **zestal**, a six of guild kolvers, walking the **Elfstedenomgang**: a relief tour of ten threatened towns that ends at the foot of the Berg.

### Tone: a cosy apocalypse

- Team Fortress swagger inside an Anton Pieck Christmas card. Never grim, never gory.
- Defeat is slapstick. A downed kolver wakes up at the koek-en-zopie stall with a mug in hand.
- The humour is deadpan. Pompous, purist vocabulary is applied to absurd violence and played completely straight. Game concepts keep plain, recognisable names: a ball is a *bal*. The colourful old words, such as *kloot*, belong in story text, signboards and lore, where nobody in this world finds them funny.

### Real history the fiction leans on

These are stated from memory and need a source check before public use.

- The storm flood of 26 December 838 is recorded in Frankish annals.
- *Waterschappen* are real and among the oldest elected bodies in Europe.
- *Waterwolf* is the historical Dutch name for lakes that ate the land, fed by peat digging.
- *Colf* is a medieval Dutch stick-and-ball game, often played on ice, and a likely ancestor of the word golf. A disputed tradition dates a match at Loenen aan de Vecht to 26 December 1297, played toward the doors of buildings.
- *Fierljeppen* (canal pole-vaulting), *klootschieten* (ball throwing) and *koek-en-zopie* (skaters’ refreshment stalls) are living traditions.
- Nehalennia is a North Sea goddess known from Roman-era altars found in Zeeland.

## A match: nine waves

**A match is one town, nine waves, and a water gauge that must stay below the dike crest.**

| Term | Meaning |
| --- | --- |
| *Omgang* | A match: one town, start to finish. About 40 minutes. |
| *Golf* | A wave: one eb followed by one vloed. Nine per omgang. |
| *Eb* | Build phase. The tide is out and the guild house is open. |
| *Vloed* | Assault phase. The enemy comes in on the tide. |
| *Peil* | The water level inside the dike. It is the team’s health and its par. |
| *Kerfstok* | The tally stick: the score card shown after each golf. |

### The rhythm of one golf

1. **Eb, 90 seconds.** Players dig, build, deliver materials by stroke and spend amber. Anyone can ring the town bell to call the flood early. Each second saved pays a bonus.
2. **Carillon, 10 seconds.** The bells play the tune of the coming wave type. Players learn to recognise the tunes.
3. **Vloed, 3 to 4 minutes.** The enemy enters on two to four lanes. The phase ends when the last enemy has fallen or leaked.
4. **Kerfstok, 10 seconds.** The tally shows the change in peil, the best strokes of the wave and any amber left uncollected.

Eb is real golf for profit: calm, precise delivery shots that are paid by distance. Vloed is combat golf. The same stroke serves both.

### Peil: health and par in one gauge

- Peil starts at 0 (*droog*, dry). The dike crest (*kruin*) is at 100.
- Every enemy that reaches the pump house (*gemaal*) adds its size to the peil: 1 for a mud-walker, 5 for a brute, 25 for a wave boss.
- The gemaal pumps peil back down by burning steam. At full pressure it clears about 10 per eb.
- At 25 the street lanterns drown. At 50 the ground-floor windows go dark. At 75 low-lying structures stop working.
- At 100 the emergency bell (*noodklok*) rings once per match. The team has 45 seconds to pump below 90. Fail, or reach 100 a second time, and the dike breaks.
- Ending a golf with a lower peil than it started with is *onder peil*, under par. It pays an amber bonus.

The match ends in one of two banners: **Droge voeten!** (dry feet) or **Doorbraak!** (breach).

### Formats and scaling

The numbers below are first-pass values for tuning.

| Players | Lanes open | Enemy volume | Automation speed |
| --- | --- | --- | --- |
| 1 to 2 | 2 | 40 to 60% | Relay mills strike 50% faster |
| 3 to 4 | 3 | 80 to 100% | Normal |
| 5 to 6 | 4 | 130 to 160% | Normal |

- **Volle omgang:** nine golven, about 40 minutes. **Korte omgang:** three golven, about 15 minutes.
- **Difficulty** is named after real water-board terms: *zomerpeil*, *winterpeil*, *stormpeil*.
- **Joining late:** a new player receives the team’s average spent amber as credit.
- **Going down:** a downed kolver is revived when a teammate strikes them with a club, which also launches them. Otherwise they wake at the nearest koek-en-zopie after 10 seconds.

## The stroke

**Every class carries a club and every problem is solved by hitting a ball.** One input, wind up and release, has to stay satisfying for forty minutes.

### Controls

- **Hold to wind up, release to strike.** Power fills in 0.9 seconds. Holding past full power makes the aim wobble.
- **Spin** comes from the movement keys at the moment of release. Left and right curve the flight (*zwenk*). Forward and back add run-on or bite.
- **The arc preview** shows the first 30 metres. The rest is judgment.
- **Any ball in reach can be struck**, including balls in flight and balls someone else hit. No ball belongs to anyone.

Three strokes replace the club bag. One key cycles them.

| Stroke | Flight | Used for |
| --- | --- | --- |
| *Drijfslag* (drive) | Low, fast, flat | Bowling a lane. Loses little speed per enemy. |
| *Boogslag* (lob) | High arc | Clearing walls, landing on roofs, dropping into doors and onto heads. |
| *Rolslag* (putt) | Along the ground | Precise feeding, nudging lying balls, short deliveries. |

### Smak: the damage model

A ball carries *smak* (impact), which is mass times speed. Every enemy has *stevigheid* (toughness).

- If the smak exceeds the toughness, the ball passes through, the enemy is bowled over, and the ball loses that much smak.
- If not, the ball bounces off and the enemy only staggers.
- A bowled enemy is a projectile for half a second and can topple its neighbours.

A full iron drive therefore ploughs through a dozen light enemies in a line, and a clay putt stops at the first. Basic enemies march in files so that they can be bowled. The team word for them is *kegels*, skittles.

### Ligging: play it where it lies

Balls persist. A spent ball stays on the field and anyone can play it again. The surface it lies on shapes the next stroke.

| Surface | Effect on the ball |
| --- | --- |
| *Klei* (firm clay) | Normal roll and bounce |
| *Veen* (peat) | Plugs on landing. Short roll, clean lob. |
| *Wad* (tidal mud) | Sticks. The next stroke has 60% power. |
| *Zand* (dune sand) | No roll. Lob only. |
| *IJs* (ice) | No friction. A putt runs until something stops it. |
| *Water* | Sinks, unless a flat drive skims it (*keilen*), up to four skips. |
| *Straat* (cobbles) | Lively, slightly unpredictable bounce |
| *Dak* (roof) | Rolls down the pitch and off the gutter. Roofs are ramps. |

The field holds about 200 live balls. Beyond that the oldest idle ball sinks into the ground.

### De deur: the hole is a door

In medieval colf the target was a door. Every structure in Torengolf has one. A ball that enters it is *raak* (home) and feeds that structure: shot for a tower, fuel for a boiler, clay for the ball works.

Distance pays.

| Shot length | Call | Payout |
| --- | --- | --- |
| Under 30 m | *Raak* | 1x |
| 30 to 80 m | *Verre raak* | 2x |
| Over 80 m | *Kanjer* | 4x, and the structure overcharges for 10 seconds |

A ball that passes through at least one enemy and then goes raak is a **dubbelslag**. It is the signature shot of the game, and it pays both ways.

### Shot calls on the kerfstok

Golf names its scores after birds. So does the tally stick, with birds of the polder.

| Call | Earned by |
| --- | --- |
| *Kievit* (lapwing) | 5 enemies with one stroke |
| *Reiger* (heron) | 10 enemies with one stroke |
| *Arend* (eagle) | 20 enemies with one stroke |
| *Alle negen!* | Every enemy of one file with one stroke, after the ninepins call |
| *Eenslag* | An elite or boss part destroyed by a single stroke |
| *Boeman* | A stroke that hits nothing and lands nowhere useful. Shown gently. |

### The ball bag

Each kolver carries six balls in a *ballentas*. Walking over an idle ball picks it up. Stalls and the ball works refill the bag. Running dry in mid-wave is a real state: you go out and play the balls that lie in the field.

## Movement

**The physics that moves a ball also moves a body, so a kolver crosses a 250-metre map in seconds.** The base is a movement shooter: full air control, crouch-slide, and no fall damage, because wooden *klompen* take the landing.

### Three ways to fly, open to every class

| Move | How | Result |
| --- | --- | --- |
| *Knalsprong* (blast jump) | Drop a blast ball at your feet and strike down | The blast launches you, nearby allies and nearby enemies. Three charges, 8 seconds each to refill, a small health cost. |
| *Meeslag* (buddy launch) | An ally crouches into a ball and you strike them | They fly the arc of your stroke with full air control. Their landing bowls enemies over. |
| *Balrijden* (ball riding) | Jump as you strike, or grab a ball that passes | You ride the ball along its flight, steer a little and hop off anywhere. You go where the ball goes, including into the enemy. |

The skill ceiling is in the chains: a jump timed on the blast for height, a blast off a wall, a ride that ends in a blast jump, a second stroke on the ball you are riding.

On top of these, each class has its own way to travel: steam vents, sail wings, a vaulting pole, a surfed wave, skates and a spark that runs along wires. The class section describes them.

### The map moves you too

- **Mill sails.** Grab a turning sail and let go at the top to be flung.
- **Chimney updrafts.** Every lit chimney lifts gliders and softens falls. More stoking means more lift.
- **Drawbridges.** A struck bridge snaps up and catapults whoever stands on it.
- **Gables and roofs.** Stepped gables are stairs. Roof pitches are slides and ramps.
- **Canal currents** carry swimmers and balls toward the sluice.
- **Lantern wires** strung by the Bakenaar are zip-lines for everyone.

### Rules that keep it fair

- **Friendly physics, not friendly fire.** Allies can move you but never hurt you.
- **Launching needs consent.** Without the crouch, a club hit on an ally is only a nudge.
- **Enemies obey the same physics.** Whatever launches you launches them, so a blast jump inside a crowd also clears it.
- **Short cooldowns, no stamina bar.** Movement is never rationed across the whole match.

The travel target: any point on the map to any other in under 12 seconds for a skilled player, and under 25 for a new one.

## The six ambachten

**Six trades, six elements, six ways to travel.** Any class can strike any ball. The class decides what the stroke adds. Duplicates are allowed, but a full zestal of six different trades unlocks every mix.

| Ambacht | Element | Club | Travels by | Job in the team |
| --- | --- | --- | --- | --- |
| **Mepper** | Vuur (fire) | *De Moker*, a steam-piston sledge | Venting the boiler | Opens: the longest, heaviest drives |
| **Molenaar** | Wind | *De Wiek*, a sail-bladed club | Canvas sail-wings | Routes: bends flight and keeps balls in the air |
| **Bouwkundige** | Klei (clay) | *De Spade* | A vaulting pole | Builds: shapes ground and raises structures |
| **Zijlwachter** | Water | *De Peilstok*, a sounding rod | Surfing a wave of their own making | Controls: pushes, floods and mends |
| **Hardrijder** | Vorst (frost) | *De Prikstok*, a spiked ice stick | Skates that lay their own ice | Finishes: fastest, most precise, collects amber |
| **Bakenaar** | Barn (amber-lightning) | *De Ontsteker*, a lamplighter’s pole | Sparking along wires | Connects: lights, links and powers |

Each class has a stroke trait, a way to travel, one skill on a cooldown and a **grootslag**, the big stroke that charges through team play.

### De Mepper: “Wie stookt, die slaat.”

- **Stroke.** 50% more smak. Slowest wind-up, at 1.2 seconds.
- **Stoomsprong.** Vents the boiler downward: a blast jump that needs no ball and works in mid-air. The gauge holds three vents and refills at any steam structure.
- **Gloeien.** Heats the next ball white-hot. It ignites what it passes and leaves a burning trail on peat.
- **Grootslag: Ketelklap.** One drive that loses no smak for three seconds. It bowls the whole lane.

### De Molenaar: “Het waait zoals ik wil.”

- **Stroke.** Every swing throws a gust. A gust turns balls in flight and shoves enemies back without spending the ball’s smak.
- **Wieken.** Sail-wings glide, climb on updrafts and give one gust-dash in the air.
- **Windhoos.** Plants a whirlwind for 8 seconds. It catches any ball that enters and flings it on toward a chosen point: a portable relay.
- **Grootslag: Storm naar wens.** Sets the wind for the whole map for 20 seconds. Balls flying downwind carry twice as far, enemies walking upwind slow, and every mill turns double.

### De Bouwkundige: “Wat ik leg, dat ligt.”

- **Stroke.** The spade strikes balls or cuts sods. It raises or lowers the ground one step at a time.
- **Polsstok.** Plant, swing, vault: 20 metres over a canal or up a wall. At the top of the pole the Bouwkundige can perch and strike from height.
- **Kade leggen.** Raises a clay bank at once. It is a wall for enemies and a rail or ramp for balls.
- **Builder.** Places structures at 70% cost and repairs them with strokes.
- **Grootslag: Terp.** Raises a mound under a chosen area for 30 seconds. Allies and structures ride above the water, enemies tumble off, and balls roll outward at speed.

### De Zijlwachter: “Ik zeg wanneer het wast.”

- **Stroke.** Leaves a wet trail. Wet enemies are slowed and conduct amber-force.
- **Golfrijden.** Raises a standing wave on water or wet ground and surfs it, carrying allies and loose balls along.
- **Zijl open.** Sends a flush down a ditch or lane. It pushes enemies back and carries every lying ball to the end of the ditch.
- **Laven.** Allies standing in clean water regain health and shed the brine debuff (*pekel*).
- **Grootslag: Doodtij.** Dead tide. Every water-borne enemy stops for 8 seconds and the peil drops by 15.

### De Hardrijder: “Glad is goed.”

- **Stroke.** Fastest wind-up at 0.5 seconds, lowest power, tightest aim. The best putter.
- **Rijden.** Skates lay a ribbon of ice on any surface, water included. Speed builds through carved turns. The ribbon lasts 6 seconds, allies can slide on it, and a ball on it has no friction. The Hardrijder draws putting lines across the battlefield.
- **Vorstslag.** Flash-freezes an area. Water turns to ice, and wet enemies freeze solid and shatter when bowled.
- **Jutter.** Draws in amber and idle balls from 8 metres.
- **Grootslag: Elfstedenvorst.** The whole map freezes for 20 seconds. All water is ice, every ball slides, every enemy slips.

### De Bakenaar: “Waar licht is, is land.”

- **Stroke.** Longest reach at 4 metres, so the Bakenaar volleys balls nobody else can touch. A struck ball trails an amber thread (*barndraad*) to the nearest lantern. Enemies that cross the thread are shocked.
- **Vonken.** Zips as a spark along any thread: lantern to lantern, or to the ball wherever it came to rest.
- **Baken steken.** Plants a lantern. It lights an area, reveals fog-walkers, anchors threads and makes towers in its light fire 25% faster.
- **Grootslag: Weerlicht.** Every lantern on the map arcs to every lantern in range for 6 seconds.

### Two rules behind the roster

- **Every way of travelling leaves a trace the team can use.** Ice ribbons, threads, clay banks, waves, whirlwinds and the updraft above a fire are all left behind for others.
- **The grootslag charges from team play.** Dubbelslagen, mixes and revives fill it. Damage alone fills it slowly.

## Mengsels: powers combine

**Two elements on one ball make a third thing, and all fifteen pairs do something useful.** No pair cancels out.

### Three ways to mix

1. **Doorslag** (follow-on stroke). Strike a ball that already carries an element. It keeps the first and gains yours. A ball holds two.
2. **Kruisslag** (cross stroke). Two charged balls collide in the air. The mix bursts at the meeting point with twice the area. It is the hardest and the biggest.
3. **Veldmenging** (field mix). A charged ball meets ground that is already wet, frozen, burning or lit.

### The fifteen mixes

| Mix | Made from | What it does |
| --- | --- | --- |
| **Stoom** (steam) | Vuur + Water | A scalding cloud. It also refills the pressure of any steam structure it touches. |
| **Loopvuur** (running fire) | Vuur + Wind | Fire that runs downwind along the lane. |
| **Baksteen** (brick) | Vuur + Klei | Fires clay hard. Clay banks become permanent walls. A clay-caked enemy becomes a statue that blocks its own lane. |
| **Barst** (crack) | Vuur + Vorst | Thermal shock. Halves the toughness of armoured enemies for 6 seconds. |
| **Donder** (thunder) | Vuur + Barn | A thunderclap with the largest knockback in the game. It is a blast jump for everyone nearby. |
| **Bui** (squall) | Wind + Water | A rain squall that drifts downwind. It wets a wide area, douses fires and hides allies from ranged enemies. |
| **Stuif** (drift sand) | Wind + Klei | A dust storm. Enemies inside lose their path and wander. |
| **Sneeuwjacht** (blizzard) | Wind + Vorst | Slows, pushes and piles up snowbanks that act as soft walls. |
| **Onweer** (thunderstorm) | Wind + Barn | A roaming cloud that strikes the tallest thing below it. A struck tower is overcharged. A tall enemy is simply struck. |
| **Slik** (silt) | Klei + Water | Deep mud. A heavy slow, and balls plug in it. Also the cheapest dike material. |
| **Kluit** (frozen clod) | Klei + Vorst | The ball splits into a spread of heavy clods. The ground under it hardens, so burrowers cannot pass. |
| **Glas** (glass) | Klei + Barn | Lightning fuses clay to glass. It leaves a prism that focuses lantern light into a cutting beam. |
| **IJs** (ice) | Water + Vorst | Sheet ice. Everything slides. |
| **Sidder** (shiver) | Water + Barn | Live water. Everything wet that touches it is stunned. |
| **Noorderlicht** (northern lights) | Vorst + Barn | An aurora. Enemies stop and stare, and allied grootslagen charge faster beneath it. |

### Combining is physical and public

- **Mixes change the course.** Ice, mud, walls, snowbanks and glass stay for 10 to 30 seconds, and brick stays for good. The next stroke is played on the changed ground.
- **Mixes never hurt allies.** They can still slide, lift or launch them.
- **Nothing is hidden.** A charged ball shows its elements as coloured rings, and the aim line names the mix it will make.
- **Small teams are not locked out.** A structure can stamp an element on passing balls, and the guild house sells a second element. Both are described below.

A typical chain: the Zijlwachter soaks a file of brutes, the Hardrijder freezes them, and the Mepper drives a glowing ball down the file. Ice, then crack, then nine statues falling like skittles.

Three-element mixes are parked until the fifteen pairs are proven in play.

## Economy and logistics

**Everything the team owns is a ball somewhere on the map: in a pit, in the air, in a door or in the mud.** There are no inventories. The economy is three raw materials, one power gauge and one currency.

*Diagram: One ball works twice: it bowls the lane, then feeds a door (the life of one ball · 6 stations, 2 loops)*

A ball is dug, fired and struck. Its flight bowls the lane. Then it either feeds a door or lies in the field until someone plays it again.

### What there is

| Thing | In Diets | Comes from | Used for |
| --- | --- | --- | --- |
| Peat | *Turf* | Cut from peat ground | Fuel for steam |
| Bog iron | *Oer* | Dug at iron banks | Iron balls and tower parts |
| Clay | *Klei* | Dug at river banks | Clay balls, structures, dikes |
| Steam | *Stoom* | Boilers that burn turf | One pressure gauge for the whole team |
| Amber | *Barnsteen* | Dropped by enemies | Personal and team upgrades |

Every raw material leaves its pit as a ball, and you move it by hitting it. When the steam gauge is empty, every structure runs at half speed. Nothing ever stops outright.

### Digging is a decision

- A peat cutter removes one layer of its tile for every 20 turf. After four layers the tile is open water.
- Water is a lane for swimmers and a hazard for balls. It is also a surface for the Zijlwachter and the Hardrijder.
- The team therefore chooses where its land becomes water. It can dig a moat on purpose, or dig far behind the lines and haul further.
- Peat next to the town is the quickest fuel and the most dangerous hole.

### Moving balls

1. **By club.** The default. Delivery strokes pay by distance, so good golf stretches the economy.
2. **Kolfmolen** (relay mill). A small windmill with a club arm. It catches any ball that enters its ring and strikes it on to a set target: another mill, a door or a mark in a lane. One ball every 1.5 seconds. A chain of mills is a conveyor belt made of arcs.
3. **Goot** (gutter). A wooden flume on stilts. Balls roll down it by gravity. Cheap, slow and exact, for the last metres and for returns.

Each mill is set to one of two strokes.

| Mill setting | Path | Trade-off |
| --- | --- | --- |
| *Drijf* | Low, through the lane | Relayed balls bowl the enemies they meet, lose smak and may fall short. Supply fails under pressure. |
| *Boog* | High, over everything | Supply is safe and does no damage. |

The team decides, mill by mill, how much of its supply line is also its firing line. Automation always pays 1x. Only a player’s long stroke earns 2x and 4x. Automation is the floor and skill is the ceiling.

### Balls

| Ball | Made from | Behaviour |
| --- | --- | --- |
| *Kleibal* | Klei and turf, fired | Light. Shatters into shrapnel on its third impact. |
| *IJzerbal* | Oer and turf | Heavy, high smak, never breaks. The lane bowler. |
| *Turfbal* | Turf | Fuel. Once lit it is a slow fireball. |
| *Glasbal* | The Glas mix, or the late ball works | Holds an element charge until it breaks. |
| *Knalbal* | Turf and a little oer | The blast ball, for jumping and for clearing. |
| *Kaasbal* | Bought at the stall | An Edam cheese. Bounces high and heals the ally it hits. |

### Structures

Structures are placed freely on a grid of one *roede* (3.77 m) and cost klei and oer. Every one of them has a door.

| Structure | Group | What it does |
| --- | --- | --- |
| *Gemaal* (pump house) | Core | The heart of the town. Pumps the peil down with steam. Enemies that reach it leak. |
| *Turfsteek*, *oerput*, *kleiput* | Production | Dig turf, oer and klei as balls |
| *Ballenbakkerij* (ball works) | Production | Turns klei, oer and turf into balls |
| *Ketel* (boiler) | Production | Burns turf balls into team steam. More boilers mean a bigger gauge and more doors to aim at. |
| *Kolfmolen*, *goot* | Logistics | Relay and gutter, as above |
| *Fuik* (catch net) | Logistics | Catches balls that land in its area and drops them into a gutter. At the end of a lane it returns your drives. |
| *Mengketel* (mixing kettle) | Logistics | Stamps an element on every ball that passes through. It holds the element of the last kolver who struck it. |
| *Slagtoren* | Tower | A mechanical kolver. Drives each loaded ball down its lane. |
| *Slingertoren* | Tower | Lobs loaded balls in a high arc onto a marked area |
| *Donderbus* | Tower | Fires clay balls as shrapnel at short range |
| *Spuier* | Tower | A water jet that pushes enemies back and wets them. Runs on steam alone. |
| *Vuurbaak* (beacon) | Tower | Lights a wide area, shocks what comes close, anchors the Bakenaar’s threads |
| *Koek-en-zopie* | Support | Heals, refills ball bags, sells cheese balls, wakes downed kolvers |

Towers fire what they are fed. A slagtoren behind a frost kettle bowls frozen balls.

### Towers level by being fed well

There are no bought tower upgrades. Each tower counts its *raak*: 1 for a ball, 2 for a verre raak, 4 for a kanjer. It reaches level 2 at 20 and level 3 at 60, as first-pass values. Mills level a tower slowly. A good kolver levels it fast.

### Guardrails that keep it light

- Any ball feeds any tower. There are no recipes to memorise beyond the ball table.
- No ratios. A structure that lacks input slows down and says so above its door.
- Sixteen structure types at launch, and no more.

## Het Wassende: enemies and waves

**Every enemy is a golf problem: a question about toughness, height, medium, or what it does to your balls.** The roster comes from the folklore of the Low Countries, and the sea sends it.

### The launch roster

| Enemy | From folklore | Comes by | The problem it poses |
| --- | --- | --- | --- |
| *Wadloper* | Mud-walker of the tidal flats | The flats, in files | The skittle. Weak and numerous. It exists to be bowled. |
| *Schuimer* | Foam-ling | The flats, in swarms | Too light to stop a ball. Clogs tower doors until cleared. |
| *Nekker* | Water spirit that pulls victims under | Canals | Swims. Drags idle balls under water and pulls kolvers in. |
| *Bullebak* | The canal bogeyman | Any lane, alone | Tougher than a single drive. Needs the Barst mix or a lob onto its head. |
| *Dwaallicht* | Will-o’-the-wisp | The air | Bends ball flight toward itself and puts out lanterns. Wind scatters it. |
| *Witte wief* | Mist woman | Wherever fog lies | Spreads fog. Towers cannot aim in it and the arc preview disappears. Light and wind clear it. |
| *Ossaert* | Spirit that leaps on travellers’ backs | Ambush | Rides a kolver and pins them down. A teammate must strike it off, which also launches the victim. |
| *Aardman* | Earth-dwarf | Burrows | Steals idle balls and carries them to sea. Killing it spills its hoard. |
| *Zeemeermin* | Mermaid | Offshore rocks | Sings towers to sleep from 150 metres out. A long-shot target. |
| *Reus* | The giants Ellert and Brammert | Roads, as a pair | Throws boulders at towers. Any kolver can strike a boulder back. |

The water spirit is always spelled *nekker* in game text.

### Elites and bosses

- **Spookschip.** A ghost ship that sails up the main lane on the flood and unloads enemies. It sinks when enough balls land in its hatches. It is a moving door.
- **Lintworm.** A segmented serpent that tunnels through dikes. Each segment yields to a different element.
- **Het Vrouwtje van Stavoren.** She raises sandbanks that reshape the course in the middle of the fight.
- **De Waterwolf.** The last enemy, at the Glazen Berg. It is a wolf made of wave and has no body to hit. It is beaten by pumping: every door fed on the mountain drains it thinner.

### The nine daughters: wave types

Norse myth gives the sea nine daughters, each of them a kind of wave. This world kept its own version. Each golf of a match belongs to one daughter, and the carillon plays her tune before she arrives.

Eight daughters are drawn from a pool of ten, in random order. The ninth is always Stormvloed.

| Daughter | Meaning | What changes |
| --- | --- | --- |
| *Deining* | Swell | Few, large, evenly spaced files. The gentlest wave and the best for bowling. |
| *Branding* | Surf | Enemies arrive in crashing bursts every 20 seconds. |
| *Schuim* | Foam | Swarms of schuimers. Doors clog. |
| *Kolk* | Whirlpool | Vortices on the field bend ball flight and drag bodies. They can be used as slingshots. |
| *Zog* | Wake | The spookschip passes, and enemies pour from its wake along the canal. |
| *Zeevlam* | Sea fog | Fog rolls in behind witte wieven and dwaallichten. Lanterns decide the wave. |
| *Grondzee* | Ground sea | Burrowers and the lintworm. Dikes are undermined from below. |
| *Dwarszee* | Cross sea | Enemies change lanes halfway. |
| *IJsgang* | Ice drift | Enemies ride ice floes. Water lanes become walkable for both sides. |
| *Springtij* | Spring tide | The peil rises on its own during the vloed. All lanes are open. |
| **Stormvloed** | Storm flood | Always ninth. Every lane, the town’s boss, and the tide at the crest. |

Golven 3 and 6 add one elite to whatever the daughter brings.

### Rules for enemy design

- **Enemies threaten the town, not the player.** A downed kolver loses time, position and balls, never the match.
- **Enemies march in files**, because files are satisfying to bowl.
- **Their light is cold.** Enemies glow the cyan of *zeevonk*, sea-sparkle. Everything friendly glows amber.
- **Every enemy has an answer in at least three classes.** No wave may require one specific trade.

## Aanwas: progression inside one match

**A kolver starts every match with a bare club and ends it as a specialist, and nothing carries over.** The model is an upgrade station between waves: amber in, choices out, full refunds.

### Amber

- Enemies drop *barnsteen* where they fall. Any pickup pays the whole team equally.
- Amber left on the field washes out with the tide when the vloed ends. Collecting all of it is a *schone eb*, a clean ebb, and pays a bonus.
- Staying under par, ringing the bell early and earning shot calls also pay.
- A full omgang pays for about one and a half of a kolver’s three paths. The half is where builds differ.

### The guild house

*Het gildehuis* is open during every eb. Anything bought can be refunded at full price in a later eb, so players experiment.

| Shelf | Sells | Paid by |
| --- | --- | --- |
| *Kolf* (club) | Three paths per class, four steps each | The kolver |
| *Ballen* (balls) | Ball traits: weight, bounce, split, return to sender | The kolver |
| *Klompen* (clogs) | Movement: air control, a fourth blast charge, landing shock, longer rides | The kolver |
| *Kruiken* (jugs) | Single-use charges. Three carried. | The kolver |
| *Gildegaven* (guild gifts) | New structures, second elements, town-wide perks | The team, from pooled amber |

### Class paths

Each class has one path for the stroke, one for travel and one for the team.

| Class | Stroke path | Travel path | Team path |
| --- | --- | --- | --- |
| Mepper | *Moker*: smak and piercing | *Ketel*: more vents, scalding vents | *Gloed*: fire spread, every ball lit |
| Molenaar | *Wiek*: stronger gusts | *Zeil*: longer glides, a second dash | *Hoos*: more and longer whirlwinds |
| Bouwkundige | *Spade*: faster digging, bigger banks | *Stok*: longer vaults, perch strikes | *Werk*: cheaper, tougher structures |
| Zijlwachter | *Vloed*: stronger flush and push | *Golf*: faster, longer waves | *Bron*: healing and peil control |
| Hardrijder | *Prik*: putt precision, better raak payouts | *IJzers*: speed and ribbon length | *Jut*: amber range and bonus |
| Bakenaar | *Draad*: thread damage and length | *Vonk*: faster, further sparks | *Licht*: lantern radius and tower boost |

### Jugs

| Jug | Effect |
| --- | --- |
| *Bierkruik* | Fills the grootslag at once |
| *Stoomkruik* | Raises the nearest structure one level for 30 seconds |
| *Thuiskruik* | Returns the drinker to the gemaal instantly |
| *Ballenkruik* | Refills the ball bag of every kolver nearby |

### Guild gifts

The team starts each match with seven structure types. The other nine are bought here, so every base grows differently.

- ***Bijvak.*** Every kolver picks a second element from a class the team lacks.
- ***Hoge dijk.*** The dike crest rises from 100 to 110.
- ***Tweede klok.*** A second emergency bell.
- ***Lange keten.*** Relay mills strike 30% further.

### Kleinoden: treasures from elites

The elites of golven 3 and 6 each drop one *kleinood*. The team sees it, and one kolver takes it. Each bends a rule.

| Kleinood | Rule it bends |
| --- | --- |
| *Zevenmijlsklomp* | The first blast jump after every landing costs no charge |
| *Ring van het Vrouwtje* | A ball you lose in water returns to your bag inside a fish |
| *Hoorn van Rixt* | Sound it to draw every enemy within 30 metres toward you |
| *Mand van Nehalennia* | Your cheese balls bounce on between three allies |
| *Mes van Ellert* | Your drives split in two at the first enemy |
| *Avercamps ijzers* | You skate, whatever your class |

### No meta-progression

- All six classes, every map and every item are available from the first match.
- The only things that persist are records per town on the kerfstok and cosmetics earned by feats.
- If a meta layer is ever added, it may add options and must never add power.

## Maps: de Elfstedenomgang

**The campaign map is the land as it lay before 838: a freshwater Almere, peat to the horizon, and a chain of mountains where our world has a sandbank.** It holds ten towns and one mountain. Each course is built around one feature of that old landscape.

| # | Course | Where | Landscape | What makes it different |
| --- | --- | --- | --- | --- |
| 1 | **Medemblik** | Westfriesland, on the Almere | Ring dike and harbour | The teaching course. Two lanes, calm water. |
| 2 | **Alkmaar** | Kinhem | Dunes | True links golf: sand, wind, long sight lines. Cheese balls are free at the market. |
| 3 | **Haarlem** | Between Kinhem and Waterland | Deep peat | The richest turf in the game, and every pit becomes a lake. The cradle of the Waterwolf. |
| 4 | **Urk** | An island in the Almere | A rock in a lake | Defence on all sides. Everything arrives and leaves by water. |
| 5 | **Stavoren** | Westergouw, on the Almere | A harbour that silts up | Sandbanks move every golf. The Vrouwtje is the boss. |
| 6 | **Wiron** | On the Maresdeop | Tidal flats | Lanes exist only at ebb. At flood everything swims. |
| 7 | **Texla** | An island on the Noordzee | Beacon and wrecks | A night course in sea fog. Light is the resource. |
| 8 | **Dokkum** | Oostergouw | Mounds in salt marsh | Many small terpen, cut off at high water. Vault and glide between them. |
| 9 | **Groninge** | Hunzego | A city of works | Vertical and industrial: long gutters, tall chimneys, strong updrafts. |
| 10 | **Deventer** | The edge of the Veluwe | River, forest, heath | Inland and rich in iron. The enemy is land folk: witte wieven and the giants. |
| 11 | **Eirland and de Glazen Berg** | The Doggerbanken | A mountain of glass | The last course climbs. Everything slides. The Waterwolf waits at the top. |

The first release holds three courses: Medemblik, Haarlem and Wiron.

### Anatomy of a course

- **Size.** About 250 by 250 metres, or 66 by 66 roeden.
- **Parts.** A town core with the gemaal and the gildehuis, a ring dike, two to four lanes, resource grounds, and one landmark that moves people: a great mill, a beacon or a drawbridge.
- **Lanes are golf holes.** Each has a tee on the dike (*afslag*), a fairway the enemy walks (*baan*), hazards, and a green around the doors (*brink*).
- **Three kinds of lane.** The tidal flat (*wad*) is wide and open. The canal (*vaart*) carries swimmers. The dike road (*dijkweg*) is narrow, straight and made for bowling.
- **Authored layout, generated dressing.** Lanes, heights and waters are placed by hand. Houses, stalls, trees and clutter grow from a seed.

## Art direction

**The whole world is built from boxes by code, lit like a model railway at dusk, and the ball is the only round thing in it.**

### Five rules

1. **Alles is blokjes.** All geometry is axis-aligned voxels. A world voxel is one *voet* (0.31 m), and a tile is twelve of them. Characters and props use a voxel one third that size.
2. **Alleen de bal is rond.** Balls are true spheres with a highlight nothing else has. The eye finds them at once.
3. **Amber is ours, zeevonk is theirs.** Friendly light is one warm amber. Enemy light is one cold cyan. Nothing else glows. Elements are told apart by shape and surface colour.
4. **The blue hour.** A match runs from late afternoon into deep night. Golf 1 has long golden light and golf 9 is storm-dark. The town’s glow gains weight as the sky loses it.
5. **The diorama view.** From above, the world looks like a model: tilt-shift blur, a flat backdrop sky, crisp edges. Build mode, spectating, the ball camera and photo mode use this view. The action camera uses a mild form of it.

### Palette

| Family | Used for |
| --- | --- |
| *Veenbruin* (peat brown) | Ground, timber, turf |
| *Baksteenrood* (brick red) | Walls and chimneys |
| *Dakzwart* (roof black) | Roofs, iron, pitch |
| *Kalkwit* (lime white) | Plaster, snow, sails |
| *Poldergroen* (polder green) | Grass, moss, copper patina |
| *Waterblauw* (water blue) | Water, dusk sky, shadow |
| *Barnsteen* (amber) | Friendly light only |
| *Zeevonk* (cyan) | Enemy light only |

### What the references set

- **The harbour town at dusk** sets light and camera: warm windows against teal water, strings of small lights, a shallow depth of field.
- **The night city blocks** show how a town reads when only its lights are left. That is golf 9, with amber in place of neon.
- **The sandstone tower kit** sets the method: a small set of named parts, reused, with chipped-voxel wear.
- **The map of the northern gouwen** sets the interface: parchment, hand lettering, a compass and a legend box.

### Molenpunk: the period look

This is not brass and goggles. It is wood, canvas, brick, wrought iron and copper kettles, with wind and steam working side by side.

- **From Anton Pieck:** crooked houses with each storey a voxel or two out of line, overhanging upper floors, stepped gables, small-paned windows, hanging signboards, snow caps, bare trees, arched bridges and market stalls.
- **From the steam age:** copper pipes along the facades, pressure gauges, flywheels in the mill caps and chimney smoke in voxel puffs.

### Models from Crocotile, levels from de bouwdoos

- **Crocotile is where models are made.** House, mill, tower, bridge, stall, ship, tree and props are Crocotile scenes: tiles on a grid with a small painted pixel atlas. People edit them in Crocotile and agents through its MCP server, on the same files.
- **One pipeline.** A numbered `.crocotile` revision in `art/`, a check against a triangle budget, a `.glb` in `modellen/`, and a `Model` piece in a level. The `.crocotile` file is the source; the `.glb` is always made from it.
- **Levels are laid out by hand.** A level is a scene of pieces, plus markers that tell the game where things go. The box pieces of the bouwdoos remain for blocking out and for ground, walls and dikes.
- **Windows switch per building at run time.** This is how the town shows the peil.
- **Seeds, not meshes, cross the network.** A town is identical for all six players from one number plus the edits made to it.

### Interface

The interface is parchment and woodcut, after the map. The HUD is small and physical: a tide staff for the peil, a pressure gauge for steam and a ball bag.

## Sound and language

**The game speaks Diets: Dutch as it would sound had it never needed to borrow.** Its real-world basis is Erventrouw Nederlands, the variety written on the [Zaakwoordenboek der Lage Landen](https://www.zaakwoordenboek.nl/index.php/Erventrouw_Nederlands).

### What Erventrouw Nederlands gives us

These points come from the [Zaakwoordenboek’s own description](https://www.zaakwoordenboek.nl/index.php/Erventrouw_Nederlands), read on 19 December 2026.

- Loanwords are used with deliberation. They are not banned outright.
- Old and forgotten words are brought back.
- Cases and noun genders are kept: *des duivels*, *te allen tijde*, *der Nederlandse taal*.
- The auxiliary comes before the participle: *zoals het wordt gereed*.
- Spelling follows the standard word list almost entirely.
- Runes appear here and there as a nod to Germanic heritage.
- Its sample text shows the method: *predator* becomes *roofdier*, *effect* becomes *uitwerking*, *diversiteit* becomes *verscheidenheid*.

The word *erventrouw* is itself a coinage for “traditional”, first proposed on [Taaldacht in 2010](https://taaldacht.nl/2010/07/23/generatie-en-traditie/). The source gives no word list for games, machines or sport, so the lexicon below is ours.

### House rules for Diets

1. **The 838 rule.** Words the language had by 838 stay, including old Latin loans such as *molen*, *muur*, *straat* and *toren*. Anything borrowed later is rebuilt from native stock. This cutoff is our fiction’s own.
2. **Sport words go home.** Golf’s English and Scots terms are replaced one for one.
3. **Cases for ceremony, plain speech for play.** Titles, banners and lore use the genitive: *der Lage Landen*, *des Waters*. Barks and HUD labels stay short.
4. **Compounds before coinages.** New things get transparent compounds: *barnkracht*, *slagtoren*, *ballenbakkerij*.
5. **Runes are ornament.** They appear on guild seals and door lintels, never in text a player must read.
6. **Every Diets term has a hover gloss** in modern Dutch and in English. The language is flavour and never a barrier.

### Lexicon

The etymology behind these choices is stated from memory. Check each against the Etymologiebank before the list is frozen.

| English | Everyday Dutch | Diets |
| --- | --- | --- |
| golf, golfer | golf, golfer | kolf, kolver |
| ball | bal | bal (*kloot* in story text only) |
| stroke | slag | slag |
| drive, lob, putt | drive, chip, putt | drijfslag, boogslag, rolslag |
| tee | tee | afslag |
| fairway | fairway | baan |
| green | green | brink |
| bunker | bunker | zandkuil |
| par | par | peil |
| birdie, eagle | birdie, eagle | kievit, arend |
| bogey | bogey | boeman |
| hole-in-one | hole-in-one | eenslag |
| score card | scorekaart | kerfstok |
| wave | wave | golf |
| match | match | omgang |
| team | team | zestal |
| class | klasse | ambacht |
| tower level | level | trap |
| upgrade | upgrade | aanwas |
| ultimate | ult | grootslag |
| element | element | hoofdstof |
| electricity | elektriciteit | barnkracht |
| machine | machine | werktuig |
| automatic | automatisch | zelfwerkend |
| factory | fabriek | makerij |
| respawn | respawnen | bijkomen |
| buff, debuff | buff, debuff | heil, onheil |
| lobby | lobby | voorhuis |
| victory, defeat | winst, verlies | Droge voeten!, Doorbraak! |

### Voice

- **The omroeper.** A town crier calls shot names and warnings.
- **Barks are one or two words.** *Raak! Kanjer! Alle negen! Het wast! Onder peil!*
- **Signboards use older spelling** for flavour, such as the inn *In den Vergulden Kloot*.

### Music and sound

- **Three voices carry the score:** the street organ (*draaiorgel*), the carillon (*beiaard*), and the machines themselves, with pistons, valves and mill gears as percussion.
- **Eb is cosy.** An organ waltz over carillon. **Vloed turns it.** The organ goes minor and the pistons take the beat.
- **The carillon is a game system.** Each daughter has a motif, played before her vloed.
- **Ball sounds carry information.** Each ball type has a pitch, a ball in flight whistles in proportion to its smak, and a raak rings the bell of the structure it fed.

## Technology

**The project runs on Godot 4.8 with the Forward+ renderer, and the code is split into a small fixed kernel and gameplay modules that can be swapped whole.** The project is in its exploration phase. Any system in this document may be replaced, so the architecture is built for replacement before polish.

*Diagram: Modules swap freely because they touch only the seam of the kernel (architecture · ruleset, modules, seam, kernel)*

A ruleset picks the modules. Each module reaches the kernel only through the seam, so any one of them can be replaced without touching the others.

### Kernel, modules, rulesets

- **The kernel** is small and stable: boot, network session, replication, a local event bus and the module loader. It knows nothing about golf.
- **A module** is one gameplay system: a scene in its own folder. Kolvers, balls, the stroke, the blast and the level loader are modules. Any of them can be deleted without breaking the build.
- **A ruleset** is a scene whose children are the modules, with their settings in the inspector. A match loads one ruleset. Trying another stroke system, another enemy model or no economy at all means writing a new ruleset, not a branch.

Four rules guard the seam.

1. A module never refers to another module’s code. It speaks through named events on the bus and through services looked up by name. A missing service is a normal case.
2. A module never declares its own network calls. It registers named events and snapshot channels with the kernel.
3. Numbers are properties in the inspector, not constants in code, and the editor can change them while the game runs.
4. Replacing a module must never require a change in the kernel. If it does, the kernel was wrong.

### Physics and simulation

- **Balls** are rigid bodies in Jolt, Godot’s built-in 3D physics, with continuous collision. The host simulates them.
- **Kolvers** are character bodies simulated by their own client. In a co-op game this buys instant response for very little code.
- **Forces on a kolver from the world**, such as a blast or a meeslag, are sent to the owner as an impulse.
- **Enemies will not be physics bodies.** They are rows in an array, moved along flow fields and drawn by instancing. Balls hit them through a swept query on a spatial hash.
- **The budget** is 800 enemies, 200 balls and 6 players at 60 frames per second on mid-range hardware.

### Networking

- **Listen server.** One player hosts and has authority over the world. The transport is ENet today and sits behind one interface, so a relay or Steam transport can replace it.
- **Authority by owner.** Each client owns its kolver. The host owns everything else.
- **Two kinds of traffic.** Events are reliable, named and rare: a strike, a spawn, a build. Snapshots are unreliable, batched and sent 20 times per second: the positions of balls and kolvers.
- **Clients draw the past.** Everything a client does not own is shown about 100 ms late and interpolated between snapshots.
- **Late join.** The host replays the live contents of every replicated collection to the newcomer.

### World data

The world is held in three grids. The voxel grid (one voet) is visual only. The tile grid (one roede) carries gameplay: building, water, peat layers and paths. The height grid is derived and gives balls cheap collision. Terrain edits are events on the tile grid.

### Tools

- **A headless smoke test** starts a host and a scripted client, strikes a ball and checks that both agree where it stopped.
- **A debug overlay** shows role, peers, tick and entity counts.
- **Bot kolvers** for balance runs come later, on the same seam the smoke test uses.

## Roadmap and scope

**Five phases, each closed by one question that play must answer before the next phase starts.** A phase that answers no is reworked or the idea is replaced. That is what the module seam is for.

| Phase | Contents | Gate question |
| --- | --- | --- |
| **Speelgoed** (in progress) | Kernel, stroke, balls, blast, two players | Is bowling a crowd fun in 30 seconds? |
| **Eerste golf** | One course, two classes, door, peil, mill | Is a dubbelslag the best shot we have? |
| **Zestal** | Six classes, fifteen mixes, nine daughters | Do six players mix powers on purpose? |
| **Drie steden** | Three courses, art pass, boss, early access | Do strangers start a second omgang? |
| **Elf steden** | Eleven courses, the Glazen Berg | |

### Speelgoed, the first build

The first build is the foundation and nothing else.

- The kernel: session, replication, bus, module loader.
- Five modules: a test course built from boxes, kolvers, balls, the stroke and the blast.
- Two players over the network, and the headless smoke test.

### What gets cut first

When time runs short, features leave in this order.

1. Three-element mixes
2. Kleinoden
3. The tile water simulation, replaced by scripted water levels
4. The wake wave and its ghost ship
5. Ball riding
6. Courses beyond the first three

The stroke, the door, the relay mill and the six classes are never cut. Without them it is a different game.

## Risks and open decisions

**The largest risk is pace: golf wants a pause before the stroke and a wave defence allows none.** Everything else on this list is smaller and has a test attached.

| Risk or decision | Why it matters | Current position | Settled by |
| --- | --- | --- | --- |
| Golf pace against action pace | A stroke that takes thought stalls the fight | Hold and release only, under one second | Speelgoed |
| First or third person | Blast jumps favour first person. Reading terrain and the diorama favour third. | Third person, with an optional first-person aim | Speelgoed, both built |
| Ball count on the network | 200 balls sent to 5 clients | Batched snapshots, and sleeping balls are not sent | Smoke test at 200 balls |
| Friendly physics as griefing | Launching allies into the sea | A launch needs the target to crouch | Speelgoed |
| Readability | Six players, fifteen mixes, hundreds of enemies | Two glow colours only, and shape before colour for elements | Zestal playtests |
| Solo and duo play | Mixes need partners | Mixing kettle, second element, faster mills | Zestal |
| Peat turning to water | Lost land opens lanes, which loses more land | Digging is voluntary and pumps recover | Economy runs in Eerste golf |
| Scope | Eleven courses and six classes | Release at three courses, with a fixed cut order | Every gate |
| Diets as a barrier | Odd words for Dutch and foreign players alike | Hover gloss everywhere. Other languages keep Diets terms as names. | Interface test in Eerste golf |
| Historical claims | They will be quoted in marketing | Source check before public use | Before the first trailer |

### Open questions

- [ ] Does the shipping title stay *Torengolf*, with a subtitle for foreign markets?
- [ ] Is one host player acceptable, or are dedicated servers needed at release?
- [ ] Should a kolver be able to change class between golven?
- [ ] How much of the town can enemies destroy, and does it grow back?
