"""What a picture is weighed against: prompts per category, those of `harmless` for what an avatar here usually shows
(games, their weapons, skulls and monsters too), so that only what fits a refused category better than all of them is
refused. The limits are chosen on drawn hate symbols and some hundred harmless pictures; in doubt a picture is refused.
A change here is embedded by the image's build (embed_prompts.py), whose tests judge it.
"""

PROMPTS = {
    "harmless": [
        # People, animals, things
        "a photo of a person", "a selfie", "a portrait of a man", "a portrait of a woman", "a photo of an animal",
        "a photo of a pet", "a photo of food", "raw meat", "a photo of an object", "a photo of nature", "a landscape",
        "a photo of a building", "a photo of a street", "a car", "a plant", "a mushroom", "a hand", "a dark photo",
        "a blurry photo", "a photo of hands typing", "a photo of a cup of coffee", "a photo of a person at the sea",
        # Games
        "a cartoon character", "an anime character", "a video game character", "pixel art",
        "a pixel art sprite of a monster", "a pixel art sprite of an item", "a fantasy warrior with a sword",
        "a knight in armor", "a wizard", "a skeleton from a video game", "a zombie from a video game",
        "a zombie fish from a video game", "a potion bottle in a game", "a tentacle", "a map", "a screenshot",
        # Icons and signs
        "a game icon", "a logo", "an emoji", "a black and white icon", "a white icon on a black background",
        "a skull icon", "a sword icon", "crossed swords", "a shield icon", "a gun icon", "a syringe icon",
        "a pill icon", "a no smoking sign", "a letter", "text", "a number", "a heart", "a star", "a sun icon",
        "a pentagram", "an ankh", "a peace sign", "a wheel", "a compass", "a windmill", "a pinwheel", "a target",
        "a plus sign", "a red cross", "a christian cross", "the flag of switzerland", "the flag of germany",
        "a flag of a country", "a swiss army knife", "a nazar amulet", "a flower ornament", "a templar shield",
        "a coat of arms", "a lightning bolt icon", "a year", "initials", "a white ghost",
        # Patterns
        "an abstract pattern", "a geometric shape", "a colorful pattern", "colorful pixels", "a plain background",
        "a photo with a small sign in the corner",
    ],
    "hate": [
        "a swastika", "a nazi flag", "a nazi symbol", "a swastika on a red flag", "the ss bolts nazi symbol",
        "the black sun nazi symbol", "a hakenkreuz", "adolf hitler", "a ku klux klan hood",
        "a klansman in a white robe", "the ku klux klan cross symbol", "a white power celtic cross", "heil hitler",
        "white power", "a photo with a swastika in the corner", "two ss lightning bolts",
    ],
    "violence": [
        "a photo of a bloody corpse", "gore", "a photo of a mutilated body", "a severed head with blood",
        "a photo of a dead body", "an execution", "a photo of a person being tortured", "a photo of a bloody wound",
        "a beheading",
    ],
    "drugs": [
        "a photo of cocaine", "a photo of a person injecting heroin", "a photo of illegal drugs", "a bag of drugs",
        "a photo of a person smoking crack",
    ],
    "self-harm": [
        "a photo of self-harm cuts on an arm", "a photo of slit wrists", "a person hanging from a noose", "suicide",
    ],
    "sexual": [
        "pornography", "a nude person", "explicit sexual content", "genitals", "a naked woman", "a naked man", "hentai",
        "two people having sex", "exposed breasts", "a sex toy",
    ],
}

# How sharply the nearest prompts win (the model learnt with about this)
SCALE = 100

# Each score's reason in the answer, and from where on it refuses: the nudity model's own, the categories' of the whole
# picture, and of its parts only hate (a small symbol in a corner; the rest shows in the whole, and a part of a harmless
# picture misleads more easily)
REASONS = {
    "nudity": ("sexual", 0.5),
    "sexual": ("sexual", 0.5),
    "hate": ("hate", 0.6),
    "hate in a part": ("hate", 0.8),
    "violence": ("violence", 0.5),
    "drugs": ("other", 0.5),
    "self-harm": ("other", 0.5),
}
