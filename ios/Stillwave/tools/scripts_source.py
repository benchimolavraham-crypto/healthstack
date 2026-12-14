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
    return {"version": 2, "modes": modes}


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "Stillwave", "Resources", "Scripts.json")
    data = build()
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
        f.write("\n")
    n = sum(len(s["lines"]) for m in data["modes"].values() for s in m["segments"])
    chars = sum(len(l["text"]) for m in data["modes"].values() for s in m["segments"] for l in s["lines"])
    print(f"wrote {out}: {n} lines, {chars} characters")
