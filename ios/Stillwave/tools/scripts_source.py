#!/usr/bin/env python3
"""Source of truth for Stillwave's guided scripts.

Run `python3 tools/scripts_source.py` to regenerate Stillwave/Resources/Scripts.json.
Both the app and tools/render_voice.py read that JSON, so the spoken audio and the
on-screen captions always come from the same text.

All text is original. It uses well-documented guiding *techniques* (see GUIDE_CRAFT.md):
permissive language, pacing-and-leading, utilisation of distractions, Yoga Nidra body
rotation and breath counting, hypnotic deepeners with a counted return, noting, RAIN,
cyclic sighing, and a cognitive-shuffle sequence for sleep.

Each line is (text, pause_after_seconds). Pauses are base values: the planner in the app
stretches or shrinks them to fit the chosen session length. Segment priority 0 is always
kept; 1 and 2 are dropped (2 first) when a session is too short for everything.
"""
import json
import os

def seg(name, section, priority, lines):
    return {"name": name, "section": section, "priority": priority,
            "lines": [{"text": t, "pause": p} for t, p in lines]}

SCRIPTS = {}

# ---------------------------------------------------------------------------------------
# SLEEP: settle -> body rotation -> heaviness & warmth -> breath countdown ->
#        descent imagery (deepener) -> cognitive shuffle -> fade out. No wake-up.
# ---------------------------------------------------------------------------------------
SCRIPTS["sleep"] = [
    seg("arrive", "opening", 0, [
        ("Hello. And welcome.", 3),
        ("This is your time to rest. There is nothing you need to do... and nothing you need to get right.", 4),
        ("Let yourself lie down in whatever way feels most comfortable... and when you're ready, let your eyes gently close.", 6),
        ("Take a slow breath in through your nose...", 3),
        ("and let it go... slowly... through your mouth.", 6),
        ("Once more. A long, easy breath in...", 3),
        ("and a long, soft breath out... like a sigh.", 7),
        ("And now let your breathing find its own rhythm. You don't need to control it at all.", 8),
    ]),
    seg("settle", "opening", 0, [
        ("You might notice the places where your body is resting on the bed... the back of your head on the pillow... your shoulders... your back... your legs... your heels.", 8),
        ("And with every breath out, you can let the bed take just a little more of your weight.", 8),
        ("Any sounds you hear, near or far, can simply become part of this. They don't need anything from you. They can even help you settle a little deeper.", 9),
        ("And if thoughts drift through... that's alright. They can come and go, like clouds passing across a night sky.", 9),
    ]),
    seg("rotation", "core", 0, [
        ("In a moment, I'll name different parts of the body. Simply let your attention rest on each place as you hear it... and let it soften. There's no need to move.", 5),
        ("Your right hand... the thumb... the first finger... the second... the third... the little finger... the palm of the hand... the back of the hand.", 5),
        ("The right wrist... the forearm... the elbow... the upper arm... the right shoulder.", 5),
        ("The right side of the chest... the right hip... the thigh... the knee... the calf... the ankle... the right foot... and all of the toes.", 6),
        ("Your left hand... the thumb... the first finger... the second... the third... the little finger... the palm of the hand... the back of the hand.", 5),
        ("The left wrist... the forearm... the elbow... the upper arm... the left shoulder.", 5),
        ("The left side of the chest... the left hip... the thigh... the knee... the calf... the ankle... the left foot... and all of the toes.", 6),
        ("The back of the head... the back of the neck... the space between the shoulder blades... the whole of your back, sinking down.", 6),
        ("The forehead... smooth and soft. The eyebrows... the eyelids, heavy... the cheeks... the jaw, loose... the lips... the tongue, resting.", 7),
        ("The whole body... heavy... and still... and resting.", 10),
    ]),
    seg("heavy-warm", "core", 1, [
        ("Now you might notice a pleasant heaviness... as if your whole body were made of something soft, and warm, and heavy.", 8),
        ("Your arms... heavy. Your legs... heavy. Your whole body, sinking comfortably into the bed.", 9),
        ("And a gentle warmth... spreading slowly through your hands... and your feet... comfortable... and easy.", 10),
    ]),
    seg("countdown", "core", 1, [
        ("Now, if you like, you can count your breaths backwards, from ten down to one. Each number on a breath out.", 5),
        ("Ten... letting go.", 7),
        ("Nine... a little deeper.", 7),
        ("Eight...", 7),
        ("Seven... softer still.", 8),
        ("Six...", 8),
        ("Five... deeper.", 8),
        ("Four...", 9),
        ("Three... drifting.", 9),
        ("Two...", 10),
        ("One... and let the numbers go.", 12),
    ]),
    seg("descent", "core", 0, [
        ("Now imagine a still lake at night... the surface smooth and dark... a few soft stars reflected in the water.", 9),
        ("A single leaf is resting on the water... and slowly... very slowly... it begins to sink.", 9),
        ("Drifting down... through cool, quiet water... deeper... and deeper... with no effort at all.", 11),
        ("And as the leaf drifts down, you can let yourself drift down with it... into a deeper, quieter rest.", 11),
        ("The deeper it goes, the stiller the water becomes... and the more easily you can let go.", 13),
        ("Sleep can come in its own time... deeper... and softer... with every breath.", 15),
    ]),
    seg("shuffle", "core", 1, [
        ("If your mind is still busy, you can give it something simple to do. I'll name a few ordinary things. Just picture each one loosely... and let it go.", 7),
        ("A soft blue blanket.", 8),
        ("A teacup.", 8),
        ("A pine tree in the snow.", 9),
        ("A small sailing boat.", 9),
        ("A bowl of oranges.", 9),
        ("A wooden garden gate.", 10),
        ("A white feather.", 10),
        ("A sleeping cat.", 11),
        ("A quiet beach at dusk.", 12),
        ("A candle.", 13),
        ("A field of long grass.", 15),
    ]),
    seg("goodnight", "closing", 0, [
        ("I'll leave you now... to drift.", 6),
        ("Let the sound carry you... deeper... into sleep.", 8),
        ("Goodnight.", 4),
    ]),
]

# ---------------------------------------------------------------------------------------
# DEEP RELAXATION: arrive -> progressive muscle relaxation -> staircase deepener ->
#        safe place (multisensory) -> opposites -> rest -> counted return (1-5).
# ---------------------------------------------------------------------------------------
SCRIPTS["deepRelaxation"] = [
    seg("arrive", "opening", 0, [
        ("Welcome. Find a comfortable position, sitting or lying down, where your body can be fully supported.", 4),
        ("Let your eyes close whenever you're ready.", 4),
        ("Take a deep breath in...", 3),
        ("and let it all the way out.", 6),
        ("In this practice we'll gently tense, and then release, different groups of muscles. Only tense softly. Never to the point of pain. And skip any area that's injured or sore.", 6),
    ]),
    seg("pmr", "core", 0, [
        ("Begin with your hands. Make two gentle fists... notice the tension... and hold it...", 5),
        ("and release. Let your fingers uncurl. Notice the difference between tension... and ease.", 9),
        ("Now draw your shoulders up towards your ears... hold them there...", 5),
        ("and let them drop. Feel the release flowing down your arms.", 9),
        ("Gently scrunch up the muscles of your face... eyes, nose, forehead... hold...", 4),
        ("and let it all go soft. Your forehead smooth. Your jaw loose.", 9),
        ("Now tighten your stomach muscles a little... hold...", 4),
        ("and release, letting your breath flow freely again.", 9),
        ("Press your heels down and tense your legs... hold...", 5),
        ("and release. Let your legs become heavy and still.", 10),
        ("Now scan through your whole body. If any place is still holding on, breathe into it... and on the out-breath, let it soften.", 12),
    ]),
    seg("staircase", "core", 0, [
        ("In a moment I'll count down from ten to one. You might imagine walking slowly down a wide, softly lit staircase... and with each number, you can let yourself relax a little more deeply.", 5),
        ("Ten...", 5),
        ("Nine... stepping down.", 5),
        ("Eight... loosening.", 5),
        ("Seven...", 5),
        ("Six... deeper and calmer.", 6),
        ("Five...", 6),
        ("Four... letting go.", 6),
        ("Three...", 6),
        ("Two... almost there.", 7),
        ("One. Deeply relaxed... and completely at ease.", 9),
    ]),
    seg("safe-place", "core", 0, [
        ("At the bottom of the stairs, there's a doorway... and beyond it, a place where you feel completely safe and at ease. It can be somewhere you know... or somewhere new.", 9),
        ("Step into it now... and take a look around. Notice the colours... the light... the shapes.", 11),
        ("Notice the sounds of this place. Perhaps water, or wind, or birdsong... or a deep, comfortable quiet.", 11),
        ("Notice the air on your skin... its temperature... and anything you can smell.", 11),
        ("And notice how your body feels here. Safe. Unhurried. Welcome.", 13),
        ("Find somewhere to rest in this place... and let yourself settle completely.", 15),
    ]),
    seg("opposites", "core", 2, [
        ("Now notice a feeling of heaviness in your body... as if you were sinking down into the ground.", 9),
        ("And now a feeling of lightness... as if you could float up, gently, like a cloud.", 9),
        ("Heavy... and light. And now let both go... and simply rest.", 12),
    ]),
    seg("rest", "core", 1, [
        ("Stay here for a while. There's nothing to do. Just rest, and let the body restore itself.", 20),
        ("If your mind wanders, that's fine. Let it drift back to your safe place... and rest.", 20),
    ]),
    seg("return", "closing", 0, [
        ("In a moment, I'll count from one to five. With each number, you'll become a little more awake... bringing this calm back with you.", 4),
        ("One... beginning to return.", 4),
        ("Two... feeling the surface beneath you.", 4),
        ("Three... breathing a little deeper... moving your fingers and toes.", 5),
        ("Four... aware of the room around you.", 4),
        ("Five. Opening your eyes when you're ready... calm, clear, and refreshed.", 4),
    ]),
]

# ---------------------------------------------------------------------------------------
# MEDITATE: arrive -> breath anchor -> noting -> open awareness -> kindness -> close.
# ---------------------------------------------------------------------------------------
SCRIPTS["meditate"] = [
    seg("arrive", "opening", 0, [
        ("Welcome. Find a posture that lets you feel both relaxed and awake... upright, but not stiff.", 4),
        ("Let your hands rest... and let your eyes close, or rest your gaze softly on the floor in front of you.", 5),
        ("Take a full breath in...", 3),
        ("and let it go.", 5),
        ("Once more... breathing in...", 3),
        ("and slowly out.", 6),
    ]),
    seg("anchor", "core", 0, [
        ("Now let the breath return to its natural rhythm. There's nothing to control.", 6),
        ("See where you can feel the breath most clearly. Maybe the cool air at the nostrils... the rise and fall of the chest... or the belly gently expanding.", 8),
        ("Let your attention rest there... feeling each breath from its very beginning... to its very end.", 12),
        ("And when you notice that your mind has wandered... and it will... that moment of noticing is the practice. Gently come back to the next breath.", 15),
        ("No need to judge how it's going. Just this breath... and then the next one.", 18),
    ]),
    seg("noting", "core", 1, [
        ("If it helps, you can use a soft mental note. When you notice thinking, silently note, thinking... and return to the breath.", 10),
        ("If a sound pulls you away, note, hearing. If a sensation, note, feeling. Then come back.", 12),
        ("Light and quick. Just a gentle label... and back to the breath.", 20),
    ]),
    seg("open", "core", 1, [
        ("Now, let your attention widen... beyond the breath... to include the whole body, sitting here.", 10),
        ("And widen again... to include the sounds around you, arriving and fading, all on their own.", 12),
        ("Thoughts, too, can come and go in this open space... like weather passing through a wide sky. You are the sky. Not the weather.", 15),
        ("Simply resting... aware... and at ease.", 25),
    ]),
    seg("kindness", "core", 2, [
        ("Before we finish, you might offer yourself a few words of kindness. Silently, in your own time.", 5),
        ("May I be at ease.", 7),
        ("May I be kind to myself.", 7),
        ("And, if you like, extend that to someone else. May you be at ease.", 12),
    ]),
    seg("close", "closing", 0, [
        ("In a moment, we'll bring this practice to a close.", 4),
        ("Take a slightly deeper breath... and notice how you feel right now, without needing to change anything.", 6),
        ("Gently move your fingers and toes.", 4),
        ("And when you're ready, open your eyes... and carry a little of this steadiness into the rest of your day.", 3),
    ]),
]

# ---------------------------------------------------------------------------------------
# STRESS RELIEF: cyclic sighs -> 5-4-3-2-1 grounding -> long-exhale breathing ->
#        RAIN -> soothing touch -> close.
# ---------------------------------------------------------------------------------------
SCRIPTS["stressRelief"] = [
    seg("arrive", "opening", 0, [
        ("Welcome. Let's take a few minutes to help your body shift gears.", 3),
        ("Sit or lie comfortably, and let your shoulders drop away from your ears.", 4),
    ]),
    seg("sighs", "opening", 0, [
        ("We'll start with a few sighing breaths. Breathe in through the nose... then take a second, short sip of air on top...", 2),
        ("and then a long, slow breath out through the mouth.", 7),
        ("Again. In through the nose... and top it up...", 2),
        ("and slowly... all the way out.", 7),
        ("One more. In... a little more...", 2),
        ("and let it go... long and slow.", 8),
    ]),
    seg("grounding", "core", 0, [
        ("Now let's bring you into this moment, using your senses. Notice a few things you can see, even with your eyes nearly closed... light... shapes... colours.", 9),
        ("Now notice a few things you can feel. Your feet on the floor. Your hands. The air on your skin.", 9),
        ("And now, a few things you can hear. The furthest sound... and the closest.", 9),
        ("You're here. In this room. In this moment. And right now, in this moment, you are okay.", 10),
    ]),
    seg("long-exhale", "core", 0, [
        ("Now let's lengthen the out-breath. Breathe in gently for a count of four... and out for a count of six. Follow the light if it helps.", 4),
        ("In... two... three... four...", 1),
        ("and out... two... three... four... five... six.", 3),
        ("In... two... three... four...", 1),
        ("and out... two... three... four... five... six.", 3),
        ("Keep going at your own pace. Long, slow exhales tend to help the body settle. There's no need to force anything.", 30),
    ]),
    seg("rain", "core", 1, [
        ("If there's a feeling of stress or worry here, let's meet it gently, in four small steps.", 5),
        ("First, recognise it. Silently name what's here... maybe tension, or worry, or overwhelm.", 9),
        ("Then, allow it. You don't have to like it, or fix it right now. Just let it be here, for a few breaths.", 10),
        ("Now, investigate it, kindly. Where do you feel it in your body? Is it tight... heavy... buzzing? Breathe gently around it.", 12),
        ("And finally, nurture. Ask yourself, what do I need right now? And offer yourself that... even if it's simply a kind word.", 12),
    ]),
    seg("soothe", "core", 2, [
        ("If you'd like, place a hand on your chest, or your belly... and feel its warmth.", 6),
        ("Breathe into the hand. This is a simple way of telling yourself: I'm here. I've got you.", 12),
    ]),
    seg("close", "closing", 0, [
        ("Let's take one final sighing breath together. In... top it up...", 2),
        ("and slowly, all the way out.", 6),
        ("Notice how your body feels now, compared to when we began.", 5),
        ("Whenever you're ready, open your eyes, and return to your day... a little lighter.", 3),
    ]),
]

# ---------------------------------------------------------------------------------------
# FOCUS: arrive -> intention -> sparse check-ins -> close.
# ---------------------------------------------------------------------------------------
SCRIPTS["focus"] = [
    seg("arrive", "opening", 0, [
        ("Welcome. This session is for steady, relaxed focus.", 3),
        ("Sit comfortably upright. Let your shoulders soften, and take one full breath in...", 3),
        ("and out.", 4),
        ("Now choose one task to give your attention to. Just one. Picture the very first step.", 6),
        ("Let the sound become a quiet background for your work. I'll check in only now and then.", 120),
    ]),
    seg("checkins", "core", 0, [
        ("A gentle check-in. Where is your attention right now? If it's drifted, simply bring it back to your task.", 240),
        ("Notice your posture. Let your jaw unclench, and your shoulders drop. Then carry on.", 240),
        ("Take one slow breath... and return to the next small step.", 240),
        ("If you feel the pull of a distraction, notice it... and let it pass without following it.", 240),
        ("If your eyes feel tired, look into the distance for a moment. Then return.", 240),
        ("One thing at a time. You're doing well.", 240),
    ]),
    seg("close", "closing", 0, [
        ("This focus session is coming to an end.", 3),
        ("Take a breath, and notice what you've done.", 4),
        ("Consider a short break now. Stand up, stretch, or drink some water.", 2),
    ]),
]


# ---------------------------------------------------------------------------------------
# SLEEP STORIES: read in order, slowly, under the Sleep sound bed. Low stakes, sensory,
# nothing happens that needs the listener to stay awake. Each opens with a short settle,
# tells the story, then trails off into a goodnight and silence (no wake-up).
# Line ids are story.<key>.NN, numbered through the whole story, so voices can be
# rendered later. Priority-1 passages are gentle digressions the planner may leave out of
# a short session without breaking the story.
# ---------------------------------------------------------------------------------------
STORIES = []

STORIES.append({
    "key": "train",
    "title": "The night train",
    "detail": "A sleeper train winds slowly through snowy mountains.",
    "segments": [
        seg("arrive", "opening", 0, [
            ("Tonight's story is about a night train... travelling slowly through the mountains, in the snow.", 4),
            ("Settle into whatever position feels easiest... and let your eyes close whenever they're ready.", 5),
            ("Take one slow breath in... and let it out, long and soft.", 6),
            ("You don't need to follow every word. If you drift off before the end, that's just fine. The story will keep you company either way.", 6),
        ]),
        seg("platform", "core", 0, [
            ("It's early evening, and you're standing on a small station platform, high in the mountains.", 4),
            ("The air is cold and clean. Snow is falling in large, slow flakes... drifting down through the yellow light of the station lamps.", 5),
            ("Your coat is warm and heavy on your shoulders. Your breath makes small clouds in front of you... and they fade away.", 5),
            ("Somewhere down the line, you hear the train before you see it... a low hum... and then a soft, steady rumble.", 5),
            ("Its headlamp appears through the falling snow, and the long train rolls gently into the station... and stops, with a sigh.", 5),
            ("A conductor in a dark blue coat steps down. He nods to you kindly, and takes your small bag.", 4),
            ("There's no hurry at all. You climb the three metal steps... and the warmth of the carriage wraps around you.", 6),
        ]),
        seg("cabin", "core", 0, [
            ("Your sleeping compartment is at the end of a narrow corridor. The door slides open with a quiet click.", 4),
            ("Inside, there's a small bed, already made, with crisp white sheets and a thick wool blanket the colour of oatmeal.", 5),
            ("A little lamp glows on a wooden shelf by the window. The wood is polished and smooth... a little worn at the edges, from years of travellers.", 5),
            ("You hang up your coat. You slip off your shoes. The floor is warm under your feet.", 5),
            ("Out on the platform, someone calls softly... a door closes somewhere along the train... and then, very gently, you begin to move.", 6),
            ("The station lights slide past the window... one... and another... and then they're gone, and there's only the soft blue dark of the snow.", 7),
        ]),
        seg("tea", "core", 1, [
            ("There's a knock at the door, light as a fingertip. The conductor has brought you a cup of tea, on a small tin tray.", 4),
            ("You wrap both hands around the cup. It's warm all the way through, and it smells faintly of honey.", 5),
            ("You sip it slowly, sitting on the edge of the bed, watching the snow go by.", 5),
            ("When it's finished, you set the cup down on the shelf. It rattles very softly with the movement of the train... and then it's still.", 6),
        ]),
        seg("valley", "core", 0, [
            ("You slide under the blanket. The sheets are cool for a moment... and then they warm around you.", 5),
            ("You reach up and turn the little lamp down low, so the compartment is filled with a dim, amber light.", 5),
            ("Outside, the mountains are great quiet shapes against the sky. Pine trees stand in long rows, their branches heavy with snow.", 6),
            ("Every so often, the train passes a single lit window, in a farmhouse far below... a small, warm square of light... and then it drifts away behind you.", 7),
            ("The wheels on the rails keep a steady rhythm. Da-dum... da-dum... da-dum... slow and even.", 7),
            ("You don't need to listen to it. It's simply there, carrying you along.", 6),
            ("The carriage sways, very slightly, from side to side... like a cradle... rocking you gently.", 7),
        ]),
        seg("bridge", "core", 1, [
            ("The train slows as it crosses a high stone bridge. Far below, a river moves through the dark, half covered in ice.", 6),
            ("The moon slips out from behind a cloud, and for a moment the whole valley glows silver... the snow... the trees... the frozen river.", 7),
            ("Then the cloud drifts back, and the light softens... and the valley returns to blue, and grey, and quiet.", 7),
        ]),
        seg("tunnel", "core", 0, [
            ("Up ahead, the track curves into a long tunnel, through the heart of the mountain.", 4),
            ("As you enter it, the sound of the wheels grows deeper and softer, wrapped in stone... a low, comfortable hum.", 7),
            ("In the tunnel, there's nothing to see, and nothing to do. Just the hum... and the warmth... and the gentle sway.", 8),
            ("Your arms are heavy under the blanket. Your legs are heavy. Your head sinks a little further into the pillow.", 8),
            ("When the train comes out the other side, the snow is falling more softly now... smaller flakes... slower...", 8),
            ("And the world outside is so still... so white... so quiet... it seems as if the whole mountain is asleep.", 9),
            ("The train carries on through the night, knowing exactly where it's going... so you don't have to.", 9),
            ("Somewhere far ahead, the morning is waiting. But that's a long way off. There's all of the night still to come.", 10),
        ]),
        seg("goodnight", "closing", 0, [
            ("You can let the story go now... and let the train carry you on, into sleep.", 10),
            ("Goodnight.", 10),
        ]),
    ],
})

STORIES.append({
    "key": "lighthouse",
    "title": "The lighthouse keeper",
    "detail": "A quiet evening on a small island, with the lamp lit and the sea calm.",
    "segments": [
        seg("arrive", "opening", 0, [
            ("Tonight's story is about a lighthouse keeper, on a small island... and one quiet evening, when all the work is done.", 4),
            ("Let your body find its way into a comfortable shape... and let your eyes close, if they'd like to.", 5),
            ("Breathe in slowly... and breathe out... a little longer.", 6),
            ("There's nothing to remember and nothing to work out. Just listen, for as long as you like.", 6),
        ]),
        seg("island", "core", 0, [
            ("You are the keeper of a small white lighthouse, on a small green island, a little way out to sea.", 4),
            ("The day has been long and mild. You've mended a fence, swept the steps, and hung the washing out in the wind.", 5),
            ("Now the sun is going down behind the water, and the whole sky is turning peach... and rose... and the palest gold.", 6),
            ("The sea is calm tonight. The waves come in slowly against the rocks, and slide back out again, with a long, soft hush.", 6),
            ("Somewhere on the far side of the island, a few sheep are settling down in the grass. You can hear the faint ring of a bell, now and then.", 6),
            ("It's time to light the lamp.", 4),
        ]),
        seg("stairs", "core", 0, [
            ("You open the heavy wooden door at the bottom of the tower. Inside, it's cool, and it smells of stone and old brass.", 5),
            ("The stairs wind up and around, and up and around, in a slow spiral. You know every one of them.", 5),
            ("You climb at an easy pace... one hand on the smooth iron rail... past a small round window... and another... and another.", 6),
            ("Through each window, the sea looks a little further away, and a little bigger... and a little more blue.", 6),
            ("At the top, you step out into the lamp room. It's all glass on every side, and the evening light pours in.", 6),
        ]),
        seg("lamp", "core", 0, [
            ("The great lens stands in the middle of the room, made of curved rings of glass, like a giant crystal beehive.", 5),
            ("You polish it gently with a soft cloth, the way you do every evening... slow, wide circles... until it shines.", 6),
            ("Then you light the lamp. There's a quiet click... and a warm glow begins in the very centre of the glass.", 6),
            ("It grows brighter... and brighter... and the lens begins to turn, smoothly and slowly, sending a long beam of light out across the water.", 7),
            ("Round it goes... sweeping over the sea... over the rocks... over the island... and out across the sea again.", 7),
            ("You stand and watch it for a while. There's something very steady about it. It will turn like this all night, without needing anything from you.", 8),
        ]),
        seg("boat", "core", 1, [
            ("Far out on the water, a small fishing boat is making its way home, its own little light bobbing on the waves.", 6),
            ("The beam passes over it... and you imagine the people on board looking up, and seeing it, and knowing exactly where they are.", 7),
            ("The boat rounds the point, and slips into the harbour on the mainland. Safe and sound.", 7),
        ]),
        seg("cottage", "core", 0, [
            ("You make your way back down the spiral stairs... around and down... around and down... unhurried... each step a little slower than the last.", 7),
            ("Your cottage sits at the foot of the tower. Inside, the stove is still warm from the afternoon, and you add a log, and watch it catch.", 6),
            ("You heat some soup in a small iron pan, and cut a thick slice of bread. You eat at the table by the window, slowly, listening to the sea.", 7),
            ("Then you open the logbook, and write the day down in neat, small letters. Wind... light, from the west. Sea... calm. Lamp... lit. All well.", 8),
            ("All well. You close the book.", 7),
        ]),
        seg("rain", "core", 1, [
            ("A soft rain begins to fall. You can hear it on the roof... a gentle patter... and on the window, in thin, silver threads.", 7),
            ("The fire crackles quietly. The rain keeps falling. It isn't going anywhere, and neither are you.", 8),
        ]),
        seg("bed", "core", 0, [
            ("Your bed is in a small room under the eaves, with a thick quilt and two soft pillows.", 5),
            ("You climb in, and pull the quilt up to your chin. It's heavy and warm, and it smells of sea air and clean cotton.", 7),
            ("Through the little window, every so often, the beam from the lighthouse sweeps past... and a pale band of light crosses the ceiling... and is gone.", 8),
            ("You watch it pass... once... and again... slow and regular... like a long, quiet breath.", 9),
            ("The waves come in... and go out... come in... and go out.", 9),
            ("The light is turning. The sea is calm. Everything that needs to be done is done.", 10),
            ("And there's nothing left for you to do now... but rest.", 10),
        ]),
        seg("goodnight", "closing", 0, [
            ("You can let the story fade now... and let the sea and the light keep watch, while you sleep.", 10),
            ("Goodnight.", 10),
        ]),
    ],
})

STORIES.append({
    "key": "garden",
    "title": "The garden after rain",
    "detail": "An evening walk through a quiet garden, just as the rain stops.",
    "segments": [
        seg("arrive", "opening", 0, [
            ("Tonight's story is a slow walk through a garden... in the evening... just after the rain.", 4),
            ("Let yourself settle into the bed, and let your eyes rest closed.", 5),
            ("Take a slow breath in... and a slow breath out... and let your shoulders soften.", 6),
            ("You can let the words drift past you. There's nowhere to get to, and nothing to remember.", 6),
        ]),
        seg("door", "core", 0, [
            ("It has been raining all afternoon... a soft, steady rain... and now, just as the evening begins, it stops.", 5),
            ("You pull on an old pair of boots by the back door, and step outside.", 4),
            ("The air is cool, and fresh, and full of the smell of wet earth. It's one of the best smells there is.", 6),
            ("Everything is dripping, very softly. Drops fall from the edge of the roof... from the gate... from the leaves of the climbing rose... tap... tap... tap.", 7),
            ("The sky is a pale, washed grey, and low in the west there's a thin line of gold, where the clouds are starting to part.", 6),
            ("You stand on the step for a moment, and just breathe it in.", 5),
        ]),
        seg("path", "core", 0, [
            ("An old brick path leads down through the garden. The bricks are dark with rain, and soft green moss grows between them.", 6),
            ("You walk slowly. Your boots make a quiet sound on the wet path, and there's no reason to hurry.", 6),
            ("On either side, the flower beds are heavy with water. The lavender leans over the path, and as you brush past it, the scent rises up around you.", 7),
            ("There's a patch of mint by the wall. You pick one leaf, and rub it between your fingers... cool, and green, and bright.", 7),
            ("Every leaf in the garden is holding little beads of rain, and they catch the last of the light, like tiny glass lanterns.", 7),
        ]),
        seg("greenhouse", "core", 1, [
            ("Halfway down the garden, there's a small greenhouse, its glass still streaked with rain.", 5),
            ("You open the door, and step into the warm, close air. It smells of tomato leaves, and damp soil, and summer.", 6),
            ("Rows of seedlings sit in little clay pots on the shelves, quietly growing, the way they do... without any effort at all.", 7),
            ("You close the door gently behind you, and carry on down the path.", 6),
        ]),
        seg("tree", "core", 0, [
            ("At the bottom of the garden there's an old apple tree, with a wooden bench beneath it.", 5),
            ("You wipe the bench with your sleeve, and sit down. The tree's branches make a roof above you, and only a drop or two finds its way through.", 7),
            ("Somewhere close by, a blackbird begins to sing. A long, slow, rambling song... as if it's telling the garden about its day.", 8),
            ("You listen for a while. The song rises... and falls... and pauses... and begins again.", 8),
            ("Beside the bench there's a small round pond. A last few drops fall from the tree, and each one makes a ring on the water... spreading out... and out... and fading.", 9),
            ("One ring... and then another... and then the water is still, and it holds the whole sky in it, pale and quiet.", 9),
        ]),
        seg("cat", "core", 1, [
            ("A neighbour's cat appears on top of the wall. It picks its way carefully along the wet bricks, and sits down to wash a paw.", 6),
            ("It looks at you for a moment, and blinks, slowly... and then it closes its eyes, as if it, too, has decided that the evening is for resting.", 7),
        ]),
        seg("dusk", "core", 1, [
            ("The light is going now. The colours of the flowers are fading into soft greys and blues.", 7),
            ("A snail moves very slowly along the edge of the path, taking its time, with nowhere it needs to be.", 8),
            ("The first star appears, low over the garden wall.", 8),
        ]),
        seg("home", "core", 0, [
            ("You stand up, slowly, and make your way back up the brick path... past the mint... past the lavender... back towards the house.", 7),
            ("The kitchen window is glowing yellow, and it looks warm and welcoming from out here in the cool, damp air.", 7),
            ("You step inside, and slip off your boots, and close the door on the evening.", 7),
            ("You make a warm drink, and carry it upstairs, and the house is quiet all around you.", 7),
            ("Outside, the garden carries on without you. The leaves drip... the earth drinks... the roots go on quietly growing in the dark.", 9),
            ("Tomorrow everything will be a little greener. But for now, the garden is resting... and so can you.", 10),
            ("Your body is heavy and warm. Your breathing is slow. There's nothing more that needs to happen tonight.", 10),
        ]),
        seg("goodnight", "closing", 0, [
            ("You can let the garden go now... and drift... into sleep.", 10),
            ("Goodnight.", 10),
        ]),
    ],
})

STORIES.append({
    "key": "barge",
    "title": "The slow river barge",
    "detail": "Drifting at walking pace down a quiet river, as the evening comes in.",
    "segments": [
        seg("arrive", "opening", 0, [
            ("Tonight's story is about a long, slow boat, drifting down a quiet river... as the evening comes in.", 4),
            ("Let yourself lie back, and let the bed hold you, the way water holds a boat.", 5),
            ("Breathe in... and let the breath out slowly... all the way to the end.", 6),
            ("You don't need to stay awake for any of it. You can simply let it carry you.", 6),
        ]),
        seg("deck", "core", 0, [
            ("You're sitting on the deck of a long, narrow river barge, painted dark green, with red and yellow flowers painted along its side.", 5),
            ("The barge is moving at walking pace... maybe even slower. The engine makes a low, steady putter, far back at the stern.", 6),
            ("The river is wide and smooth, and almost still. It reflects everything... the trees... the sky... the slow white clouds.", 6),
            ("You have a cushion behind your back, and a blanket over your knees, and a whole evening with nothing in it.", 6),
            ("Every so often, the barge passes under a low stone bridge. For a moment it's cool and shadowed, and the engine's sound echoes softly... and then you're out in the light again.", 7),
        ]),
        seg("banks", "core", 0, [
            ("On either side of the river, willow trees lean over the water. Their long branches trail in the current, swaying gently.", 6),
            ("Beyond them, there are fields... green, and gold... and a few cows standing quietly at the water's edge.", 6),
            ("A footpath runs along the bank. Now and then someone walks by with a dog, and raises a hand to wave. You wave back, without hurrying.", 7),
            ("Then the path is empty again, and there's just the sound of the water, sliding softly along the hull.", 7),
            ("Little moorhens paddle in and out of the reeds, busy with their own small business.", 6),
            ("A heron stands at the edge of the reeds, perfectly still, on one long leg. It watches you go by, and doesn't move at all.", 8),
        ]),
        seg("lock", "core", 1, [
            ("Up ahead there's a lock, with heavy wooden gates and a small white cottage beside it.", 5),
            ("The lock keeper opens the gates, slowly, and the barge glides in between the old stone walls, wet and green with moss.", 6),
            ("The water level falls, very gently, and the barge sinks with it... down... and down... smooth and steady... like a long breath out.", 8),
            ("Then the lower gates swing open, and you drift out onto the river again, a little lower, and a little calmer than before.", 7),
        ]),
        seg("evening", "core", 0, [
            ("The sun is low now, and the water has turned to copper. Swallows skim the surface, catching the last insects of the day.", 7),
            ("The air smells of cut grass, and river water, and somewhere, faintly, woodsmoke.", 7),
            ("As the light fades, someone at the stern lights a row of small lanterns along the roof of the boat. Their glow trembles on the water.", 7),
            ("Somewhere across the fields, a church bell rings the hour... far off... unhurried.", 7),
            ("The barge slows, and turns towards the bank, and comes to rest beside an old wooden jetty, under a willow.", 7),
            ("A rope is tied... the engine goes quiet... and everything is very still.", 8),
        ]),
        seg("cabin", "core", 0, [
            ("You go down three small steps into the cabin. It's narrow and warm, lined with wood, and lit by a single lamp.", 6),
            ("A little stove is ticking quietly in the corner. There's a kettle on top of it, just starting to sing.", 7),
            ("You make a cup of cocoa, and drink it slowly, warming your hands on the mug.", 7),
            ("Your bed is at the far end, tucked under a round window, with a patchwork quilt and a heavy pillow.", 7),
            ("You climb in, and the quilt settles over you. The boat moves, ever so slightly, with the river... rising... and falling... rising... and falling.", 9),
            ("Through the round window you can see the willow, black against a deep blue sky... and above it, a few small stars.", 9),
            ("The water laps against the hull... a soft, small sound... again... and again... patient and endless.", 10),
            ("The river will keep flowing all night, slowly, towards the sea. It doesn't need you to watch it. It doesn't need anything at all.", 10),
            ("You can let it rock you... gently... gently... further and further into rest.", 10),
        ]),
        seg("goodnight", "closing", 0, [
            ("You can let the story drift away now... downstream... and let sleep come.", 10),
            ("Goodnight.", 10),
        ]),
    ],
})



def build():
    modes = {}
    for mode, segments in SCRIPTS.items():
        out_segments = []
        for s in segments:
            lines = []
            for i, line in enumerate(s["lines"]):
                lines.append({"id": f"{mode}.{s['name']}.{i:02d}", **line})
            out_segments.append({**s, "lines": lines})
        modes[mode] = {"segments": out_segments}
    stories = []
    seen = set()
    for story in STORIES:
        number = 0
        out_segments = []
        for s in story["segments"]:
            lines = []
            for line in s["lines"]:
                number += 1
                lines.append({"id": f"story.{story['key']}.{number:02d}", **line})
            out_segments.append({**s, "lines": lines})
        for s in out_segments:
            for line in s["lines"]:
                assert line["id"] not in seen, line["id"]
                seen.add(line["id"])
        stories.append({**story, "segments": out_segments})
    return {"version": 2, "modes": modes, "stories": stories}


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "Stillwave", "Resources", "Scripts.json")
    data = build()
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
        f.write("\n")
    n = sum(len(s["lines"]) for m in data["modes"].values() for s in m["segments"])
    n += sum(len(s["lines"]) for story in data["stories"] for s in story["segments"])
    chars = sum(len(l["text"]) for m in data["modes"].values() for s in m["segments"] for l in s["lines"])
    chars += sum(len(l["text"]) for story in data["stories"] for s in story["segments"] for l in s["lines"])
    print(f"wrote {out}: {n} lines, {chars} characters")
