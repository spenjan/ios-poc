import Foundation

struct Reply {
    let text: String
    let mood: Mood
}

/// Canned troll lines. No AI: a few keyword hooks, then a shuffled deck per scene
/// so the same line doesn't repeat back to back.
struct Replies {
    private var decks: [Int: [Reply]] = [:]
    private var relentCountdown = Int.random(in: 3...5)

    mutating func pick(scene: Int, heard: String, poked: Bool) -> Reply {
        let text = heard.lowercased()
        if poked {
            return Self.pokes.randomElement()!
        }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Self.silence.randomElement()!
        }
        relentCountdown -= 1
        if text.contains("please") && relentCountdown <= 1 || relentCountdown <= 0 {
            relentCountdown = Int.random(in: 3...5)
            return Self.relents[scene].randomElement()!
        }
        for (keys, reply) in Self.hooks where keys.contains(where: { text.contains($0) }) {
            if Bool.random() { return reply }
        }
        if decks[scene, default: []].isEmpty {
            decks[scene] = Self.lines[scene].shuffled()
        }
        return decks[scene]!.removeLast()
    }

    private static let pokes: [Reply] = [
        Reply(text: "Oi! Hands off the troll!", mood: .furious),
        Reply(text: "Poke me again and you'll be soup.", mood: .furious),
        Reply(text: "Do I look like a doorbell?", mood: .furious),
        Reply(text: "That's my good wart!", mood: .furious),
    ]

    private static let silence: [Reply] = [
        Reply(text: "Speak up, worm! I can't hear mumbling.", mood: .furious),
        Reply(text: "Nothing? You came all this way to say nothing?", mood: .smug),
        Reply(text: "Silence is not a password.", mood: .grumpy),
    ]

    private static let hooks: [([String], Reply)] = [
        (["goat"], Reply(text: "Goats! Don't talk to me about goats. Never again.", mood: .furious)),
        (["pay", "money", "toll", "coin", "gold"], Reply(text: "Gold? Hmm. Not enough gold in the world.", mood: .smug)),
        (["riddle"], Reply(text: "Riddle me this: why are you still here?", mood: .smug)),
        (["hello", "hi ", "hey"], Reply(text: "Don't you hello me. State your business.", mood: .grumpy)),
        (["name"], Reply(text: "My name is none of your business.", mood: .grumpy)),
        (["sorry"], Reply(text: "Sorry won't fix it. Nothing fixes it.", mood: .grumpy)),
        (["friend"], Reply(text: "Trolls don't have friends. We have neighbors we haven't eaten yet.", mood: .smug)),
    ]

    private static let lines: [[Reply]] = [
        // Bridge
        [
            Reply(text: "None shall cross my bridge!", mood: .grumpy),
            Reply(text: "This bridge is for trolls and very important ducks.", mood: .smug),
            Reply(text: "Turn around. Go back. Swim, if you must.", mood: .grumpy),
            Reply(text: "I've been under this bridge three hundred years. You think you're special?", mood: .smug),
            Reply(text: "Wrong answer. All answers are wrong.", mood: .furious),
        ],
        // Cave
        [
            Reply(text: "The cave says no. I am the cave.", mood: .grumpy),
            Reply(text: "Hear that echo? That's the sound of no.", mood: .smug),
            Reply(text: "Out! You're letting the dark out!", mood: .furious),
            Reply(text: "Only bats get in. Are you a bat? No.", mood: .grumpy),
            Reply(text: "My torch, my rules. Begone.", mood: .grumpy),
        ],
        // Peak
        [
            Reply(text: "The pass is closed. Forever. Because I said.", mood: .grumpy),
            Reply(text: "Brr? You think you're cold? I'm made of cold.", mood: .smug),
            Reply(text: "Go back down. Mind the avalanche. I might start one.", mood: .furious),
            Reply(text: "Nobody crosses Frostjaw's pass. Nobody.", mood: .grumpy),
            Reply(text: "Your words froze before they reached me.", mood: .smug),
        ],
        // Bog
        [
            Reply(text: "Glorp. That means no in swamp.", mood: .grumpy),
            Reply(text: "The bog keeps what it catches. Turn back.", mood: .grumpy),
            Reply(text: "You smell like soap. Disgusting.", mood: .smug),
            Reply(text: "Bubble, bubble. Go away, trouble.", mood: .smug),
            Reply(text: "I will sink you like a soggy biscuit!", mood: .furious),
        ],
        // Forge
        [
            Reply(text: "This gate was forged to keep you out!", mood: .grumpy),
            Reply(text: "I've melted better excuses than that.", mood: .smug),
            Reply(text: "Step closer and I'll make you into a horseshoe!", mood: .furious),
            Reply(text: "The furnace is hungry. Don't tempt it.", mood: .grumpy),
            Reply(text: "Hot take: no.", mood: .smug),
        ],
    ]

    private static let relents: [[Reply]] = [
        [Reply(text: "Fine. Cross quickly, before I change my mind.", mood: .relenting)],
        [Reply(text: "Ugh. Pass. And don't touch the torch.", mood: .relenting)],
        [Reply(text: "Hmph. The pole goes up. Once.", mood: .relenting)],
        [Reply(text: "Alright, alright. Hop the lily pads. Don't fall in.", mood: .relenting)],
        [Reply(text: "Very well. The gate rises. Mind the sparks.", mood: .relenting)],
    ]
}
