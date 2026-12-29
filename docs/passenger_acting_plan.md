# Passenger acting (0.7.2): plan

Status: **agreed** (owner's review 2026-12-12, decisions folded in below). When a part is agreed or changed, update this
file; the "Progress" table at the end tracks the work.

The problem today: every passenger sits in the same stiff pose (`Models.pose` sit + recline, forearms held out
level), carries the same phone while boarding, and says their lines without moving. Below: what each type carries,
what they do when nobody talks, and what they do on each of their lines and events.

## 1. Rules for everyone

**Seat.** A single rider sits behind the front passenger seat (right side of the bench). The free half of the bench
(behind the driver) is where bags, cases and toolboxes go. The couple uses both halves.

**Base pose (fixes the "arms held out").** Hands rest on the thighs or knees by default, shoulders down, back
against the backrest. Each type then overrides it (arms crossed, hand on the bag, cane, phone...).

**Who they look at.** The speaker looks at whom the line is for:
- a line to the driver ("Driver...", questions, payment lines): head turns forward-left, towards the driver's
  headrest / the mirror, so in the mirror they look *at you*;
- a line to the partner (the couple): they turn to each other;
- a line about the city: they look out of their window;
- streamer: into their phone camera.

When the **driver** speaks, the passenger looks at the driver (listening), then goes back to their idle.

**Talking hands.** While their line plays, the speaker makes small hand gestures in the rhythm of the voice
(strength per type: Exec sharp and short, Partier big and sloppy, Elder slow, Android none at all).

**Idle loop.** Between lines each type has 3-5 idle actions picked at random every 6-15 s (look out of the window,
shift on the seat, their own type actions below). Idle actions never play during a line.

**Bumps.** On a crash every passenger is thrown with the car (the current lean), then grabs something
(the door handle, the seat in front, their bag) for ~1 s, then the type's ROUGH line plays with its gesture.
The Android and the Worker don't grab anything (they don't care / are used to it).

**Paying.** At the drop-off, a passenger whose GOOD/BAD line is about money or a tip reaches forward with cash or
taps their phone; the others just get ready to leave (pick up their prop).

**Props come and go with them.** The person waiting at the pickup already holds their prop, carries it up the
stairs (who holds what, and who still uses the handrail: the table in section 2), puts it in its place when they
sit down, and picks it up again before getting out.

## 2. Props (to find as CC0 3D models; tiny ones built in code)

| Type | Carries when boarding | In the cab | Source |
|---|---|---|---|
| Exec | Briefcase in one hand, takeaway coffee cup in the other + Bluetooth earpiece (small glowing blue light) | Case on the bench beside them; cup in one hand; the hand goes up to the earpiece only while they are actually on a call, otherwise the earpiece just blinks blue now and then | case, cup: model; earpiece: code |
| Tourist | Compact camera on a wrist strap, small backpack | Backpack on the bench, camera in hand | models |
| VIP | Phone in a gloved hand, small handbag hung in the crook of the other arm (men: gloves, a slim clutch) | Bag on the lap, hands crossed over it; the phone held up now and then, never put on the seat | model |
| Partier | Phone only, glowing party necklace/bracelet | Phone in the lap (drunk selfies now and then) | necklace: code |
| Shady | Bulky, squarish dark sports bag; **always** black sunglasses and the hood up (hoodie models only: a woman's hoodie model to find) | Bag on the bench beside them, one hand on it, the other in the pocket | models |
| Couple | Both on their phones (ignoring each other); her: shoulder bag; him: the other hand on the handrail | Bag on her lap; between lines both stare into their phones, or arms crossed looking out of their windows | model |
| Elder | Walking stick (instead of the phone; the other hand still on the handrail) | Stick upright between the knees, both hands on its top | model |
| Android | Nothing to carry; a ring of light floating round the head, broken into three arcs (blue idle, amber while "thinking", red on impact; owner: a light on the temple looked like a known game) | Sits perfectly symmetric | code |
| Streamer | Phone on a short selfie stick with a small ring light | Phone held up at arm's length, filming themselves | stick + light: code |
| Worker | Metal toolbox (free hand) | Toolbox on the bench beside them, one hand on it, the other on the knee | model |

### Hands on the stairs (owner, 2026-12-12: the handrail and the phone no longer for everyone)

| Type | Left / right hand on the way up | Handrail | Car door |
|---|---|---|---|
| Exec | case / coffee cup | no: brisk, balanced | pops open by itself; puts the case on the seat, pulls the door shut with that hand |
| VIP | phone / handbag in the arm's crook, hand free | fingertips only, with distaste | opens it by the handle with two fingers |
| Partier | phone / nothing | no, wobbles: the arms fly out to balance, one grab at the rail halfway up | pops open by itself; falls onto the seat, kicks it shut with a foot |
| Shady | duffel bag / handrail | yes, both ways (owner 2026-12-23) | opens it with the bag hand still holding the bag, throws the bag in first |
| Couple | her: phone / bag strap; him: phone / handrail | him only | she opens it (phone hand), he shuts it (as now) |
| Elder | walking stick / handrail | yes, both slow | opens it by the handle (as now) |
| Android | both arms still at the sides | no: perfectly balanced, no hand moves | opens it by the handle, one smooth exact move |
| Streamer | selfie stick filming themselves / handrail (waves only while walking) | yes, both ways (owner 2026-12-23) | opens it with the free hand, still filming |
| Tourist | camera / handrail; looks around and snaps one photo on the stairs | yes | opens it by the handle (as now) |
| Worker | toolbox / handrail, leaning on it | yes, heavily | opens it by the handle, pushes the toolbox in first |

"Pops open by itself" = the taxi's rear door is powered (the driver opens it from the front): a short clunk and
hiss, the same door motion as now, no hand. Getting out works the same way in reverse (it already swings shut by
itself after the couple).

Model search: CC0 only (Quaternius, Kenney, Poly Pizza CC0), each logged in LICENSES.md before use. I'll make a
picker page (export/prop_picker.html) with renders of the candidates in the cab, so you choose the look.

## 3. Per type: idle and lines

Line numbers refer to i18n/strings.csv (e.g. BOARD_1 = `PAX_EXEC_BOARD_1`). A line by the driver is marked **D**:
there the passenger listens.

### The Exec (EXEC)
**Idle:** a silent call (only then the hand goes to the earpiece; head nods, the cup hand chops the air); otherwise the earpiece blinks blue now and then; sips the coffee; checks the watch
(wrist turns up, head down, sharp sigh); drums fingers on the briefcase; looks forward past the driver at the route.

| Line | Acting |
|---|---|
| BOARD_1 "I have nine minutes" | taps the watch, then points forward |
| BOARD_2 "Don't talk, just fly" | raises a palm to the driver without looking, eyes out of the window |
| BOARD_3 "Farewell lies a lot" | glance at the driver, one eyebrow (head tilt), back to the window |
| TALK1_1 "cut the whole department" | on the earpiece: hand at the ear, other hand cuts sideways |
| TALK1_2 **D** "Busy day?" | holds up a finger: "one moment", ends the call (taps the earpiece) |
| TALK1_3 "Turn left, I can see the tower" | leans forward, points left past the driver's head |
| TALK1_5 "The navigator doesn't have a meeting" | sits back, taps the watch |
| TALK2_1 "How much does a cab like this make?" | leans in, open palm towards the driver |
| TALK2_3 "passive income?" | hands spread, "salesman" gesture |
| TALK2_5 "on my podcast" | finger-gun at the driver, a sip of coffee |
| ROUGH_1 | grabs the briefcase, then straightens the tie / jacket (brushes the lapel) |
| ROUGH_2 "If my coffee spills" | holds the cup up and away from the suit, glares at it, then at the driver |
| GOOD | a nod at the driver ("tip's in the app"), picks up the case |
| BAD | shakes head, jabs the cup towards the driver, picks up the case |

### The Tourist (TOURIST)
**Idle:** raises the camera to the eye, aims out of the window (different direction each time), click (shutter
sound, a small flash at night); checks the photo on the camera's screen and smiles (head bob); presses face to the
window looking down; turns round to look out of the rear window.

| Line | Acting |
|---|---|
| BOARD_1 "Can I take a picture of you?" | asks with an open hand, waits a moment; only then lifts the camera at the driver, click + flash, looks at the photo, nods (owner, 2026-12-17: ask first) |
| BOARD_2 "let's fly below floor three hundred" | fist pump, points down |
| BOARD_3 "Take the long way" | both hands spread wide, looks around |
| BOARD_4 "My wife stayed at the hotel" | shrugs, hand waves back over the shoulder; air quotes with both hands on "not on the itinerary" |
| TALK1_1/3/5 "What's that tower? / And that one?" | points out of the window at a tower each time (a different direction), camera ready |
| TALK1 **D** answers | photographs the tower after each answer |
| TALK2_1 "people live in the smog?" | leans to the window looking down |
| TALK2_3 "What's it like?" / TALK2_5 "Can I visit?" | turns to the driver, hands together, eager lean forward |
| TALK2_6 **D** "No." | sits back, small deflated shrug |
| ROUGH_1 "Whee! Again!" | both arms up like on a rollercoaster |
| ROUGH_2 "Is the shaking part of the tour?" | holds the camera to the chest, laughing |
| GOOD_1 "putting you on my fridge" | last photo of the driver, thumbs up |
| BAD | hugs the camera, looks at the walls |

### The Crown Resident (VIP)
**Idle:** hands crossed on the bag/lap, chin up; slow look out of the window (only above the smog; in the smog
they look straight ahead, displeased); inspects a fingertip after touching the door (dust); adjusts a glove/ring.

Progress (Dec 2026): gloves on both bodies (black men, ivory women; the ring was dropped). Phone idle approved.
Glove idle approved in stills and frames: the top hand held up, the other picks each glove fingertip in turn
(index to pinky). Pinch shape from the slider tool (`PINCH`, tools/render_pinch.gd `--pinch-tune`), arm pose
from the joint slider window (`GLOVE_JOINTS`, tools/acting_joints.ps1), male picking hand 6 cm further to his
left (`GLOVE_MALE_LEFT`). Next: line gestures, ROUGH, then the full acting render.

| Line | Acting |
|---|---|
| BOARD_1 "I've just had my spine aligned" | lowers into the seat slowly, hand on the lower back |
| BOARD_2 "Is it... clean in there?" | runs one finger along the seat, looks at the finger |
| BOARD_3 "You'll know it by the silence" | eyes closed, finger raised |
| TALK1_1 "Do you ever go down... there?" | small nod down at the window, not looking |
| TALK1_3 "masks with little diamonds" | hand flutters at the face (a mask) |
| TALK1_5 "You people are so funny" | a polite little laugh, hand to the chest |
| TALK2_3 "eleven thousand of them" | examines the nails |
| TALK2_4 **D** "six hundred a day too?" | freezes, slow turn of the head to the driver |
| TALK2_5 "Let's enjoy the quiet" | turns away to the window, hands re-crossed |
| ROUGH | grips the door handle with two fingers, then smooths the clothes |
| GOOD_1 "for your little family" | holds a banknote forward between two fingers |
| BAD_2 "don't want to touch the screen" | hands up, away from the phone |

### The Partier (PARTIER) — night only
**Idle:** slumped low, knees apart, head lolling; sways late and too far with every turn (twice the normal lean,
with a delay); takes a blurry selfie, then forgets the phone in the lap; hiccups (shoulders jump, a hiccup sound); dances sitting down
(shoulders and head to a beat only they hear); waves out of the window at nobody.

| Line | Acting |
|---|---|
| BOARD_1 "My hero!" | arms open to the driver, phone in hand |
| BOARD_2 "Shhh" | finger at the lips, slides down in the seat |
| BOARD_3 "Why is the party moving?" | looks around, both hands up |
| TALK1_1 "You're my best friend" | leans forward, puts a hand on the back of the driver's seat |
| TALK1_3 "Do you have any water?" | pats the pockets, looks around the seat |
| TALK1_4 **D** "a bag in the seat pocket" | glances down at the seat pocket, doesn't touch it |
| TALK1_5 "Why would I need a bag for water?" | turns to the driver, palms up, confused |
| TALK2_1 "clouds that gave up?" | face at the window, finger on the glass |
| TALK2_3 "You're deep" | points at the driver, nods slowly |
| TALK2_4 **D** "Please don't throw up" | hand over the mouth, swallows |
| TALK2_5 "It's too late for promises" | sinks back, eyes closed |
| ROUGH_1 "Slower is my friend" | hand over mouth, the other on the seat in front |
| ROUGH_2 "The car isn't" | wipes the mouth with the back of the hand, thumbs up |
| **Sick event** (MSG_PAX_SICK) | bends forward over the seat fast, hand over the mouth trying to hold it in, back pumps 2-3 times (no extra sound: the dialogue has it), then sits up and wipes the mouth with the back of the hand. No stain |
| **Reroute event** | sits up straight suddenly, points out of the side window: "there!" |
| GOOD_1 "I love you" | blows a kiss / hand on heart |
| GOOD_2 "Is this money? Keep it" | pushes a crumpled handful of cash forward |
| GOOD_3 "Don't tell my girlfriend" | finger at the lips |
| BAD_1 "I paid. Spiritually" | pats all pockets, shrugs |
| BAD_2 "Sorry about the back" | sheepish wave at the seat |

### The Shady Client (SHADY)
**Idle:** one hand on the bag, the other in the jacket/hoodie pocket; checks the rear window over the shoulder;
watches the driver in the mirror (when you open the mirror, they look straight back at you more often); pulls the
bag closer when the car slows near traffic or a patrol is around.

| Line | Acting |
|---|---|
| BOARD_1 "Don't look at me" | looks straight into the mirror, two fingers point from the eyes forward ("road") |
| BOARD_2 "Like a normal person" | flat palm moving level ("smooth") |
| BOARD_3 "I'm a dentist" | taps the bag, a too-wide smile |
| TALK1_1 "See the grey car, two lanes back?" | thumb pointing back over the shoulder, eyes on the rear window |
| TALK1_3 / TALK1_5 / TALK1_7 | stays turned to the rear window; on "Lose it" turns to the driver and jabs a finger down ("smog") |
| **Tail event** (until lost) | keeps twisting round to the rear window every few seconds; when lost: sinks back, lets out a breath, taps the bag |
| TALK2_1 **D** "What's in the bag?" | both hands on the bag, pulls it close |
| TALK2_2 "Teeth." | slow head turn to the driver, stares |
| TALK2_4 "Let's say dental supplies" | pats the bag twice |
| ROUGH | throws an arm over the bag, glares at the mirror |
| GOOD_1 "what never seeing me costs" | a roll of cash forward without looking |
| BAD | picks up the bag, shakes the head |
| Patrol sees them (report_shady) | ducks low, pulls the hood down over the face |

### The Arguing Couple (COUPLE)
P1 = right side (usually the man), P2 = left side, behind the driver (usually the woman); same for mm/ff couples.
**Idle:** both arms crossed, each looks out of their own window (backs half-turned to each other); now and then one
glances at the other and quickly looks away; a sigh with shoulders; both scroll their phones.

| Line | Acting |
|---|---|
| BOARD_1 "Tell the driver" / "You tell the driver" | he nods towards the driver; she turns to him, arms crossed |
| BOARD_2 "Hi. Sorry in advance" | she gives the driver a small wave; he turns to her, palms up |
| BOARD_3 "And no music, please, we're talking" / "We never talk" | both say it without looking up from their phones |
| TALK1_1 P2 "You forgot." | she turns to him, still arms crossed |
| TALK1_2 "celebrating it on the inside" | he hand on heart, sheepish |
| TALK1_3 P2 "Driver, would you forget...?" | she leans forward to the driver, points back at him with the thumb |
| TALK1_4 **D** "stay out of this" | both look at the driver |
| TALK1_5 "See? A professional" | he gestures at the driver, open hand |
| TALK1_6 P2 "take me to my mother's" | she turns away to the window, arms crossed tighter |
| TALK2_1 "Driver, settle this" | he leans forward, hands spread |
| TALK2_2 P2 "Don't answer that" | she puts a hand on his arm / points at the driver |
| TALK2 **D** answer | both look at the driver, waiting |
| TALK2_5 P2 "Even the driver agrees" | she claps once, points at him |
| TALK2_6 "agreed with nobody" | he throws his hands up, sinks back |
| ROUGH_1 "now we're crashing" / "I arranged the crash" | she grabs the seat in front; he deadpan, spreads hands |
| ROUGH_2 "Hold my hand" / "Hold your own hand" | he offers a hand on the seat between them; she pulls hers away and crosses her arms |
| GOOD_1 | he raises a hand to the driver; she rolls her eyes (head turn) |
| GOOD_2 "We made up!" | she leans her head on his shoulder, his arm goes round her |
| BAD_1 "even the taxi hates us" | both turn away from each other |
| BAD_2 "I'm not tipping" | he crosses his arms, chin up |

### The Old-Timer (ELDER)
**Idle:** both hands on top of the walking stick, upright; slow look out of the window, down into the smog; a
little smile and a nod to themselves; dozes for a few seconds (head sinks, wakes with a small start); adjusts the
glasses/collar.

| Line | Acting |
|---|---|
| BOARD_1 "These old knees" | sits down slowly in two steps, rubs a knee |
| BOARD_2 "Don't rush, dear" | pats the air downward, gentle |
| BOARD_3 "back when it was the Park District" | looks out of the window, down |
| TALK1_1 "I flew kites from the roof" | hand traces a kite flying up, eyes follow it |
| TALK1_3 "Progress happened" | the hand drops back onto the stick, a shrug |
| TALK1_5 "fly slower, dear" | taps the driver's shoulder/headrest once |
| TALK2_1 "My grandson drives too" | a proud nod |
| TALK2_5 "Cargo never says thank you" | wags a finger |
| TALK2_6 "Fifty-two years" | hand to the heart, looking out |
| ROUGH_1 "Oh! My heart" | hand to the chest, the other grips the stick |
| ROUGH_2 "I'm holding on" | both hands tight on the stick, chin up |
| GOOD_1 "Buy yourself a hot meal" | holds a folded banknote forward |
| GOOD_2 "You fly like my late wife/husband" | hand to the heart, warm nod |
| BAD | slowly gets up with the stick, shaking the head |

### The Android (ANDROID)
**Idle:** perfectly symmetric posture, hands flat on the knees, back off the backrest. **Does not sway with the car**
at all (the others lean, it stays upright like a gyroscope: the creepiest part). Head moves in short snaps with
dead-still pauses: forward, to the window, to the driver; the ring pulses and turns slowly. Every ~20 s: a short
"scan" (head tilts, the ring goes amber and spins fast).

| Line | Acting |
|---|---|
| BOARD_1 "Destination uploaded" | the ring flashes, head snaps to the driver |
| BOARD_2 "You will not take it" | tiny head tilt |
| BOARD_3 "My threat level is zero" | both palms shown, held still |
| TALK1_1 "Do you enjoy your function?" | head turns to the driver in two steps |
| TALK1_3 "I carry a mind" | a finger to the ring (it stops, an arc under the fingertip) |
| TALK1_5 "My body is leased too" | palm flat on the chest |
| TALK2_1 "Your blink rate" | leans forward, scanning the driver's face in the mirror, light amber |
| TALK2_3 / TALK2_5 | still, head tilted; on "keep you on a list" taps the ring |
| ROUGH (and every crash) | light flashes red, the head snaps back to centre; no grab, no sway |
| GOOD / BAD | one stiff nod; on BAD_2 the light blinks in a pattern ("sending") |

### The Streamer (STREAMER)
**Idle:** phone on the selfie stick held up at arm's length, talking silently to it (head moves, the free hand
gestures to the camera); turns the phone round to film out of the window; reads chat (brings the phone close,
laughs); makes a peace sign / pout at the camera.

| Line | Acting |
|---|---|
| BOARD_1 "Say hi to the driver!" | swings the phone to film the driver; on "...Say hi!" shakes it |
| BOARD_2 "fly through something dangerous?" | phone back to the face, bored eyes, then leans to the driver |
| BOARD_3 "I'll blur your face. Are you hot?" | phone at the driver, leans out to see the driver in the mirror |
| TALK1_1/3/5 "Chat wants / Chat says" | reads the phone, then turns it to the driver |
| TALK1 **D** answers | holds the phone towards the driver ("say it to chat") |
| TALK2_3 "Ten thousand watching! Wave!" | phone at the driver, waving |
| TALK2_4 **D** "Tip your driver" | turns the phone back to self, laughing |
| **Dare event** | aims the phone out of the windscreen past the driver, bouncing in the seat; done: arm up, cheering |
| ROUGH_1 "Clip it! Clip it!" | phone shaking in the air, the other hand jabbing at it |
| ROUGH_2 "Do it again but slower" | taps the screen, frowning |
| GOOD | selfie with the driver (phone forward-left), peace sign |
| BAD | turns the phone off, looks away |

**Stairs (owner, 2026-12-18):** they keep streaming in and out: the stick held up, talking to it (head beats, free-hand
gestures). Open: spoken chat lines on the stairs ("Okay chat, we're getting in"...) = new EN/UK/RU lines + takes, not written yet.

### The Night-Shift Worker (WORKER)
**Idle:** slumped back, one hand on the toolbox, the other on the knee; eyes on nothing; dozes (head sinks onto the
chest, stays down for 10-20 s, then a jerk awake); rubs the neck/face; rolls the shoulders; a big yawn.

| Line | Acting |
|---|---|
| BOARD_1 "Wake me if we crash" | puts the toolbox down, leans the head back, eyes closed (starts dozing at once) |
| BOARD_2 "Don't talk. Not you. Life." | a small raised hand, rubs the eyes |
| BOARD_3 "I'm the tip" | thumb at self, tired half-smile |
| BOARD_4 "We meet in the doorway" | looks down at the hands, a small smile |
| TALK1_1 "How long have you been driving?" | lifts the head, looks at the driver |
| TALK1_3 "I clean the air filters" | taps the toolbox |
| TALK1_5 "Look outside" | nods at the window (no hand: too tired) |
| TALK2_1 "You got a dream?" | turns to the driver, elbows on the knees |
| TALK2_5 "a cat in the Crown" | leans back, a short laugh, eyes closed |
| ROUGH | wakes with a jerk (if dozing), hand on the toolbox, settles back |
| GOOD | a two-finger salute to the driver, picks up the toolbox |
| BAD | waves a hand, too tired to argue |

## 4. The driver (owner: yes)

The driver's face slice in the mirror glances at the mirror on their own **D** lines and on the passenger's
"Driver..." lines.

### Later: the driver acts out their needs (owner, 2026-12-17)

Not started. Today the needs are gauges, screen effects and voice lines; the driver should also DO something, seen in
the mirror, each with its sound:

| Need | Acting | Sound, effects |
|---|---|---|
| Rage (70+, with DRIVER_RAGE lines) | the hand we can see in the mirror goes up and hits the panel above them (owner's idea); variants: a fist on the wheel, both hands thrown up, shakes the head | the hit on metal, sparks and a flicker from the panel; maybe a small dent that stays until the repair |
| Calming down (hold V) | the breathing that exists, plus the eyes shut and the shoulders dropping | el/breath_* (exists) |
| Hunger | rubs the belly, looks down at it, looks after a noodle bar's lights going by | a stomach growl |
| Fatigue | yawns behind the hand, rubs the eyes, slaps the cheek, the head sinks and jerks up | a yawn, the slap |
| Low fuel | taps the gauge, leans in to look | two taps of a finger on glass |
| A crash | ducks, a hand up in front of the face, then looks round at the passenger | the scrape that exists, a gasp |

Needs first: which of it fits into the mirror's slice (a hand above the head does, the belly may not: a tighter or wider
mirror view for a moment?), the driver's arms under the same IK as the passengers', sounds through the usual review page.

### Later: solo lines become small dialogues (owner, 2026-12-17)

The owner leans more and more towards this. Now a boarding line is one sentence nobody answers ("Can I take a picture
of you?" and the photo follows). Instead 2-4 short turns: the passenger asks, the driver answers (one of two answers, as in
the conversations: "Make it quick." / "Do I get a copy?"), the passenger reacts to THAT answer, and the action (photo, bag,
drink) waits for it. Candidates first: every BOARD line that is a question (Tourist 1, VIP "clean in there?"), then
ROUGH and the goodbyes. Needs: new driver and passenger lines in three languages, the owner's text review
(make_lines_review.py), voices for all of them, and acts per turn. `"then"` in an act (pax_acting.gd: what they do after the line) is
the hook the driver's answer would go into.

## 5. How I'll show it

- A demo flag `--pax-acting=<TYPE>` (+ `--couple=`): the car flies a fixed loop with that passenger, the
  conversation, a bump, and the type's event forced on cue; the ride ends with the drop-off.
- Each video has three parts: the boarding cut-in, the ride seen from a camera inside the cab looking at the bench,
  and the same ride in the mirror (what you actually see when playing). With voices and subtitles.
- Order, simplest first: **Worker** -> Exec -> VIP -> Elder -> Android -> Tourist -> Shady -> Streamer -> Partier ->
  Couple. The first video also shows the fixed base pose for everyone; I wait for your notes after each one (or
  each pair), and fold them into this plan.

## 6. Owner's decisions (2026-12-12)

1. Exec: case **and** coffee cup, one per hand, no handrail. The hand goes to the earpiece only on an actual call;
   otherwise the earpiece just blinks blue now and then.
2. Shady: **always** sunglasses and the hood up.
3. Partier: phone only, no can (they ask for water). Sick event: bent over the seat, hand over the mouth, no extra
   sound (the dialogue has it), no stain.
4. Props on the empty half of the bench stay visible in the mirror.
5. The driver glances at the mirror (section 4).
6. Phones kept by the VIP, the Partier, the Streamer (on the stick) and **both** of the couple (they say "we're
   talking" with their eyes in their phones). Everyone else: no phone; handrail per the table in section 2.

## 7. Props picked (owner, 2026-12-12, export/prop_picker.html)

| Prop | Pick (Poly Pizza id, author, licence) | Notes |
|---|---|---|
| Briefcase | 8j8-b-RqJ76, jeremy, CC-BY | |
| Coffee cup | fIuM_PW5prV, Poly by Google, CC-BY | |
| Sports bag (Shady) | built in code | no bulky square sports bag among the free models; first try: export/prop_candidates/hoodie_woman_and_bag.png (black holdall, grey end panels, red stripe, two loop handles), waiting for the owner's look |
| Toolbox | 20JcnkCnbAc, jeremy, CC-BY | |
| Walking stick | 91iXx7Bqnrq, Poly by Google, CC-BY | |
| Camera | 0nfSsetwy0Z, Poly by Google, CC-BY | |
| Backpack | 2g9Jm7kvIU, Quaternius, CC0 | |
| Handbag | 2dTPEuZyLyJ, jeremy, CC-BY | |
| Sunglasses | jfVp7cW8E5, J-Toastie, CC-BY | frame recoloured black too |
| Selfie stick | afItoGCR6WR, Gabriel Valdivia, CC-BY | |
| Phone | k2kgBepoMU, Quaternius, CC0 | |
| Code-built | earpiece, head ring of light, glow necklace, raised hood, cash | no sick bag (owner: nobody takes it in the dialogue) |

Shady: hoodie models only (owner). No free woman-in-hoodie model with our skeleton exists, so the woman's Shady is
F_Casual wearing the men's hoodie top (M_Casual_Hoodie `Casual_Body` bound to her skeleton: fits, see
export/prop_candidates/hoodie_woman_and_bag.png). Neither model has a raised hood (it lies flat on the shoulders), so
the raised hood is built in code on the Head bone, in the hoodie colour; approved 2026-12-12 after several passes (owner: hood = skull shape + a little, loose, hangs forward off the forehead, hair pressed flat under it, profile shows only the nose; built per height from the skull's outline at its drawn place (Quaternius head bind poses sit ~6 cm off); the hoodie's own lying hood flattened; drawstrings from the collar hanging straight past the chest; woman's hoodie down to the hips, a little baggy, sleeves untouched; bag = soft holdall), review page export/shady_look.html.
In the game: look style `Models.STYLE_HOOD` (passengers.gd SHADY `style`): Hoodie.wear + PaxProps.wear_sunglasses on every
Models.person of that look (pickup, stairs, seat, photo); the hood is built once per model and reused.
In the project: assets/models/props/*.glb, licences in LICENSES.md (2026-12-12).
CC-BY picks need their authors in the game's credits (LICENSES.md).

## Progress

| Step | Status |
|---|---|
| All 10 types | approved 2026-12-28 (owner), acting closed for 0.7.2 |
| Acting plan (this file) | agreed 2026-12-12 |
| Prop models found + picker page | done: 10 picked models in assets/models/props; sports bag in code (look to confirm) |
| Base seated pose + look-at + talking hands | built 2026-12-12 (scripts/pax_acting.gd, every type): hands on the thighs by arm IK, looks at the driver on lines, listens, talking hands, generic idles |
| Demo flag + video tooling | built: `--pax-acting=<TYPE>` (scripts/acting_demo.gd), `tools/render_acting.ps1 -Type WORKER` -> export/acting/<type>_<lang>.mp4 |
| Worker | approved 2026-12-13 (owner): toolbox on the bench with the hand on the lid, other hand on the knee (both bodies, longer upper arms), idles incl. the reworked neck rub (up past the ear, back the same way), boarding/alighting fixes (deeper sit, turn with the door, face 15 deg in getting out, hand on the rail top then to the door); lessons in .claude/skills/character-acting |
| Exec | approved 2026-12-14 (owner): briefcase on the bench (left hand), coffee cup in the right (sip centred on the mouth), seat 12 cm towards the right door (Car.SEAT_SHIFT), watch check, phone call (half-circle reach to the earpiece, approved frame by frame), line gestures (point, stop palm, chop, offer, jab, cup kept away on bumps); boarding: case + cup in hand (gripped as in the cab), no handrail, powered door, case onto the seat; BAD/GOOD reactions need no separate render: getting out looks the same either way (owner, 2026-12-17) |
| VIP | approved 2026-12-15 (owner, acting and outfits): base pose + bags approved 2026-12-14 (owner): men suit only; him a slim clutch (held by its top edge, glued to the hand on the stairs, on the lap seated), her the handbag at half size (15 cm, SwingBag: carried in the crook of the arm swinging, on the lap bottom towards the knees with the handle folded forward and jumping on bumps, resting on the skirt: LAP_LIFT measured per body); hands crossed on the bag, chin up. Idles, line gestures, ROUGH built; full videos approved. Colourful suits and dresses, gloves from the pickup on, bag and gloves picked separately, same colour allowed, shoes in the gloves' colour (2026-12-15; Exec = sober suits) |
| Elder | approved 2026-12-16 (owner): old bodies made from the young models (scripts/elder_body.gd: shape, stoop, legs at 85 %, grey hair in several cuts, beard, glasses), a walk led by the stick (right hand on it, the other on the handrail), the stick upright between the knees with both hands on its crook; it falls to the left knee when both hands are needed and is picked up again. Idles and line gestures built, knee pat with the hands only. BAD/GOOD need no separate render: getting out looks the same either way (owner, 2026-12-17) |
| Android | approved (owner): poses and ring 2026-12-16, full acting videos by 2026-12-17 (gesture timing against the pauses in the voice takes): flat hands, upright against the car's tilt, snapping head, three-arc head ring (HeadRing: blue / amber / red / "sending", off while ducking through the car door), all line acts, scan idle, arms at the sides on the stairs |
| Tourist | approved 2026-12-17 (owner; air quotes cut to a single go): camera on a neck strap, in the left hand most of the time (right one points, waves, joins it at the eye), flash and the photo on its screen (no shutter sound yet: needs the owner's review), backpack worn on the stairs; second round the same day after the owner's notes: pack 1.3 x bigger and really leaning on the seat, taken off at the car door (out of one strap, round to the front, bent forward, thrown in, up again), getting out it's passed to the other hand and put on riding down, finger-fitted camera grip, photo only after the question, air quotes; idles: photo, check the photos, face to the window, rear window; all line acts; one photo riding up. Against the plan: neck strap instead of a wrist strap; photographs the tower once, after the last of the three answers, not after each; third round: steps back and opens the door wide before bending, the pack swings wide round the arm; fourth round: all on one level (a longer landing), both hands really go through the hanging straps (frame page: tools/strap_frames.py) |
| Shady | approved 2026-12-14: bag on the bench (forearm along it), hand in the pocket, idles rear look (body + hips + knees turn, feet planted, hand braced on the bag) / mirror / wrist-only pat / window, line gestures (lean-in on the bonus, jab down, arm over the bag), bag carried lengthwise. Open: slivers under the woman's arms (sleeve fold at the elbow). 2026-12-17: the bag no longer glides at the car door (BagMoves), no step down the stairs (longer landing): approved 2026-12-17 |
| Streamer | - |
| Partier | built 2026-12-17, seated acting approved, drunk stairs (TipsyBody) approved 2026-12-17 (owner): glow necklace + bracelets (PartyGlow), late drunk sway, selfie / hiccup (the owner's hand-made takes hiccup_m/_f per language, jerks timed to them: PaxActing.HICCUPS) / seat dance / wave / loll idles, all line acts, "sick" and "there!" events; getting in: zigzag, tips backwards as the stairs start, hugs the rail with both hands, misses the door handle once, swings round with the door and catches the roof, drops onto the seat; getting out: door opens, nothing, two tries to get up, hangs on the door, rides down backwards waving, stumbles off the end, heads the wrong way, turns, bumps their head on the doorframe, jumps back, holds the head, thinks, sidesteps in. Arms reworked 2026-12-17 (fingers hold, no ragdoll elbows). Against the plan: opens the door by the handle and shuts it by hand (no pop-open, no kick) |
| Couple | approved 2026-12-17 (owner; folded arms: top hand flat in the other armpit, the under hand tucked low and tipped up, fingers fitted round the upper arm): both act on every line (acts "/1" right seat, "/2" left seat), phones between lines (put away in the pocket / her bag, never out of thin air), arms crossed to their own windows, glances, peeks at the other's phone, sigh; her shoulder bag: on the lap seated, on the shoulder with her fist round the strap on the stairs; she hooks his arm, claps, points; "we made up" = they slide together, her head on his shoulder. All pairs (mf, mm, ff); a man in her seat has no bag |
| Cut-in props (pickup, stairs, seat, alight) for every type | - |
