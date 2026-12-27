import Foundation

/// Turns a user's line into one crew member's dialect.
/// Wording may change a lot. The ask survives. Slurs and insults are never echoed.
/// Never glue a stock opener onto the raw sentence ("I'm fixin' to you are so good…",
/// "Would you please hi I need…").
enum CrewDialectRewrite {
    static func rewrite(crew: CrewTalkMember, raw: String) -> String {
        switch crew {
        case .bodieHale: return bodie(raw)
        case .titoSolano: return tito(raw)
        case .lupitaReyes: return lupita(raw)
        case .humbertoArismendi: return humberto(raw)
        case .humbertoArismendiEnglish: return humbertoEnglish(raw)
        case .juniePell: return junie(raw)
        case .pearl: return pearl(raw)
        case .sloaneMerritt: return sloane(raw)
        case .dreLacey: return dre(raw)
        case .vernonCrandall: return vernon(raw)
        case .reneBoudreaux: return rene(raw)
        case .darleneGuidry: return darlene(raw)
        case .genZ: return genZ(raw)
        case .millennial: return millennial(raw)
        case .genX: return genX(raw)
        case .genAlpha: return genAlpha(raw)
        // Mathieu and Steve have no local templates: the server's Montréal French is the line. Returning ""
        // means the translated text is shown and spoken, and raw English is never his line.
        case .mathieuTremblay, .steveGagnon: return ""
        }
    }

    // MARK: - Intent
    //
    // Keyword hits go through CrewRewriteGuard (word boundaries on folded text).
    // Nil means do not template: negation, question, opposing polarity,
    // more than one intent, or more than 12 words.

    private static func guarded(_ line: String, raw: String, fallback: String) -> String {
        guard CrewRewriteGuard.isConsistent(translation: raw, persona: line) else { return fallback }
        return safe(line, raw: raw, fallback: fallback)
    }

    /// Content words with the original sentence broken apart so a template cannot
    /// paste the raw line back on the end of a stock opener.
    private static func voicedWords(_ raw: String) -> String {
        let stop: Set<String> = [
            "the", "a", "an", "and", "or", "to", "for", "of", "me", "my", "that", "this",
            "please", "you", "your", "just", "now", "get", "it", "with", "from", "into",
            "hi", "hey", "hello", "need", "want", "are", "was", "were", "been", "have",
            "has", "had", "so", "very", "really", "all", "these", "those", "them",
        ]
        // Short, but they are the point of the sentence.
        let keep: Set<String> = ["on", "up", "in", "no"]
        let words = extractAsk(raw).split(separator: " ").map(String.init).filter { word in
            (word.count > 2 || keep.contains(word.lowercased())) && !stop.contains(word)
        }
        if words.isEmpty { return "that open item" }
        if words.count == 1 { return words[0] }
        let head = words.dropLast().joined(separator: ", ")
        return "\(head), then \(words.last!)"
    }

    private static func safe(_ line: String, raw: String, fallback: String) -> String {
        let foldedRaw = fold(raw)
        guard foldedRaw.count >= 8 else { return line }
        if fold(line).contains(foldedRaw) { return fallback }
        return line
    }

    // MARK: - Pearl

    static func pearl(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else {
            return "When you have a moment, tell me what you need."
        }
        let line: String
        let fallback = "When you have a moment, tell me the part you need help with."
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Please cut the power, and let's stay clear of it."
        case .conduit:
            line = "When you have a moment, that conduit needs to come this way."
        case .ladder:
            line = "The ladder needs to move over, if you have a moment."
        case .head:
            line = "Please mind the clearance above your head."
        case .wire:
            line = "A little more wire would help, whenever you have a moment."
        case .mess:
            line = "Someone left a mess, and I'd like to know who, when you have a moment."
        case .feeder:
            line = "Please land that feeder before lunch, if you would."
        case .breaker:
            line = "Please leave that breaker alone until we're ready."
        case .racks:
            line = "Those racks could use a proper clean, whenever you have a moment."
        case .hold:
            line = "Please hold this steady for a moment."
        case .compliment:
            line = "You've got such a gift for this, and I wanted you to hear it."
        case .greeting:
            line = "Hello there. Tell me what you need, when you have a moment."
        case .free:
            line = "When you have a moment, the thing to handle is \(voicedWords(cleaned))."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    // MARK: - Sloane

    /// Meeting-speak only. A rude line still leaves as a meeting, never as the original words.
    static func sloane(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let key = fold(trimmed)
        if let known = sloaneKnown[key] { return known }
        // Pass the raw line. scrub() splits "Don't" into "Don t" and would hide the negation.
        let topic = sloaneTopic(trimmed)
        let templates: [(String) -> String] = [
            { topic in
                "Team, I want to circle back on \(topic). I'll keep you in the loop and take the rest offline."
            },
            { topic in
                "Quick ping on \(topic). If we pivot there we move the needle without boiling the ocean."
            },
            { topic in
                "Putting \(topic) on my radar. Low-hanging fruit if we touch base and free up the bandwidth."
            },
            { topic in
                "Let's align on \(topic). I'll ping leadership so they hear it was you."
            },
            { topic in
                "Small paradigm shift: \(topic). I'll circle back once we touch base."
            },
            { topic in
                "I want \(topic) to move the needle. Let's take the low-hanging fruit and park the rest offline."
            },
            { topic in
                "Hard stop on the noise around \(topic). I'll piggyback with the folks who have bandwidth."
            },
            { topic in
                "Let's align the flywheel on \(topic). I'll keep it on my radar and bifurcate the rest."
            },
        ]
        let line = templates[rotate(key, templates.count)](topic)
        return safe(line, raw: trimmed, fallback: "Team, I want to circle back on the open item. I'll take the rest offline.")
    }

    private static let sloaneKnown: [String: String] = [
        "stop talking and get that feeder in before lunch": "Team, I want to circle back on landing the feeder before lunch. I'll piggyback with leadership so they hear it was you.",
        "kill the power": "Team, I want to circle back on cutting the power. I'll take the rest offline.",
        "hand me that conduit": "Team, let's touch base on that conduit handoff. I'll ping you and keep leadership in the loop.",
        "move the ladder": "Team, I want the ladder relocation on my radar. Let's pivot that before the hard stop.",
        "watch your head": "Team, head clearance is the North Star for this minute. Let's stay in the loop.",
        "we need more wire": "Team, wire supply is on my radar. I'll take the rest offline.",
        "who left this mess": "Team, let's bifurcate the housekeeping item from the rest of the agenda. I'll ping the owner.",
    ]

    private static func sloaneTopic(_ raw: String) -> String {
        switch CrewRewriteGuard.intent(raw) {
        case .cutPower: return "cutting the power"
        case .conduit: return "that conduit handoff"
        case .ladder: return "relocating the ladder"
        case .head: return "head clearance"
        case .wire: return "wire supply"
        case .mess: return "the open housekeeping item"
        case .feeder:
            return raw.lowercased().contains("lunch") ? "landing the feeder before lunch" : "the feeder"
        case .breaker: return "that breaker"
        case .racks: return "clearing those racks"
        case .hold: return "holding that for a moment"
        case .compliment: return "how strong this work is"
        case .greeting: return "the open item"
        case .free:
            return voicedWords(raw)
        case nil:
            // Rejected asks keep a neutral topic so a stock line cannot flip polarity.
            return "the open item"
        }
    }

    // MARK: - Junie

    /// Ornery old moonshiner from swamp country: thick backwoods speech (y'all, fixin' to,
    /// might could, reckon, yonder, a mess of, I swanee, Lord have mercy, tote, holler,
    /// young'un, plumb wore out, madder than a wet hen). Mild cussing only (damn, hell,
    /// dadgum, son of a gun). Proud and funny: no group slurs, nothing that mocks poverty.
    static func junie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        let line: String
        let fallback = "Lord have mercy, young'un, say that once more plain and I'll tend to it directly."
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Young'un, cut off the light at the box, the power too, 'fore you go actin' a fool. I swanee, I ain't totin' you to the doctor."
        case .conduit:
            line = "Sugar, tote that conduit over here directly. I reckon it'll fit finer than frog hair."
        case .ladder:
            line = "Scoot that dadgum ladder over yonder a piece and set it firm. Lord have mercy, it's wobblin' like a drunk at the still."
        case .head:
            line = "Mind your head up yonder, young'un. Crack that noggin and I'll be madder than a wet hen."
        case .wire:
            line = "[cackles] Sugar, tote me a mess more of that wire from over yonder, and don't dawdle. I'm fixin' to finish this 'fore supper, Lord willin'."
        case .mess:
            line = "Lord have mercy, this mess is ugly as homemade sin. Y'all clean it up 'fore I holler."
        case .feeder:
            line = "Hush up and pull that feeder in 'fore dinner, y'all. I'm plumb wore out waitin' 'til the cows come home."
        case .breaker:
            line = "Leave that breaker be, sugar. I swanee, touch it and I'll learn you somethin'."
        case .racks:
            line = "Them racks is dirtier than a crick bottom. Y'all might could clean 'em directly."
        case .hold:
            line = "Hold this steady for me, sugar. Steady as a jar of shine, now."
        case .compliment:
            line = "Well I'll be, young'un, that's finer than frog hair. Bless your heart, you done good."
        case .greeting:
            line = "Well hey there, sugar. Come on in, I'm just fixin' to check the still."
        case .free:
            line = "Listen here, y'all, \(voicedWords(cleaned)), over yonder directly. Lord willin'."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    // MARK: - Bodie

    /// Shown, copied, shared, docked, and spoken by Apple. Laugh tags stay in the
    /// string `/api/speak` receives so ElevenLabs can perform them.
    static func displayText(_ raw: String) -> String {
        let stripped = raw.replacingOccurrences(
            of: #"\[[^\]]{1,24}\]"#,
            with: "",
            options: .regularExpression
        )
        let collapsed = stripped.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Mellow California helper. Drawn-out vowels, filler, warm. Laugh tags sit
    /// after the ask, never before a safety instruction, and at most twice.
    static func bodie(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        let line: String
        let fallback = "Okaaay, so let's just ease into that open item, maaan. [chuckles] Easy does it."
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Duuude, kill that power first, okay. For real. [chuckles] Then we're golden, man."
        case .conduit:
            line = "Duuude, pass that conduit over when you can, maaan. Easy does it."
        case .ladder:
            line = "Okaaay, slide that ladder over, nice and easy, man. Then we're golden."
        case .head:
            line = "Duuude, mind your head up there, okay. For real. [exhales] Easy does it, man."
        case .wire:
            line = "Duuude, grab more wire, maaan. Easy does it, for real."
        case .mess:
            line = "Whoa, this mess got away from us, man. [giggles] Let's tidy it and we're golden."
        case .feeder:
            line = "Duuude, get that feeder set before the lunch bell, okay. For real. Then we're golden, man."
        case .breaker:
            line = "Duuude, that breaker stays put, okay. For real. [chuckles] Then we're golden, man."
        case .racks:
            line = "Okaaay, let's get these racks cleaned up, maaan. Easy does it."
        case .hold:
            line = "Maaan, keep a hold on this for a breath. [wheezing] Then we're golden."
        case .compliment:
            line = "Whoa, look at you, man — you're, like, a natural. [laughs] Heh-heh. Totally."
        case .greeting:
            line = "Heyyy, good to see you out here, man. Totally."
        case .free:
            line = "Okay okay, so let's handle \(voicedWords(cleaned)), maaan. [giggles] Easy does it."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    // MARK: - Lupita

    /// Mexican Spanish, Jalisco and Mexico City. Diminutives and light asides.
    /// No heavy profanity, no caricature spelling, no real person.
    static func lupita(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Like Tito: only a recognized ask gets a template. Everything else is empty so
        // callers speak the real translation. A canned fallback here made her answer
        // every question, negation, and long sentence with the same line.
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Chin, corta la corriente primero. No manches, luego quedamos tranquilos."
        case .conduit:
            line = "Pásame ese conduit, ahorita, un ladito más cerca."
        case .ladder:
            line = "Mueve esa escalera un poquito, despacito, y déjala firme."
        case .head:
            line = "Cuidado con la cabeza, chin. Despacito ahí arriba."
        case .wire:
            line = "Nos falta un poquito de cable. Tráeme más alambre, ahorita."
        case .mess:
            line = "Chin, este desorden se nos fue. Lo acomodamos juntitos y quedamos en paz."
        case .feeder:
            line = "Hay que aterrizar ese alimentador antes del almuerzo, despacito."
        case .breaker:
            line = "Deja ese breaker quieto, chin. Ahorita no lo toques."
        case .racks:
            line = "Esos racks piden una limpiadita, órale. Los dejamos bonitos."
        case .hold:
            line = "Sostén esto un momentito, despacito. Ahí mero."
        case .compliment:
            line = "Mira nada más, lo haces muy bonito. Eres un naturalito, chin."
        case .greeting:
            line = "Hola, qué gusto verte. Aquí andamos, despacito."
        case .free, nil:
            return ""
        }
        return guarded(line, raw: trimmed, fallback: "")
    }

    // MARK: - Humberto

    /// Polished Caracas Venezuelan Spanish from a seasoned master electrician in his 70s.
    /// Courteous and exact: usted, por favor, con todo respeto, mi estimado, caballero,
    /// hágame el favor, gentle chamo / warm pana, chévere, vale, bueno pues, a la orden, epa.
    /// Little or no crude slang. Only a recognized ask gets a template; everything else
    /// speaks the API's Venezuelan translation.
    static func humberto(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Mi estimado, corte la corriente primero, por favor. Así se trabaja con seguridad."
        case .conduit:
            line = "Caballero, hágame el favor de pasarme ese conduit. Se lo agradezco."
        case .ladder:
            line = "Mueva esa escalera un poquito, por favor, y déjela bien firme."
        case .head:
            line = "Con cuidado, mi estimado. Pendiente con la cabeza ahí arriba."
        case .wire:
            line = "Mi estimado, hágame el favor de traerme un poquito más de cable. Gracias, caballero."
        case .mess:
            line = "Con todo respeto, este desorden hay que recogerlo. Dejemos el área bien ordenada."
        case .feeder:
            line = "Bueno pues, caballeros, metamos ese alimentador antes del almuerzo, si Dios quiere."
        case .breaker:
            line = "Mi estimado, deje ese breaker quieto, por favor. Todavía lo vamos a revisar."
        case .racks:
            line = "Esos racks necesitan una buena limpieza, mi estimado. Hagámoslo chévere, como debe ser."
        case .hold:
            line = "Chamo, sosténgame esto un momento, por favor. Firme, así mismo, vale."
        case .compliment:
            line = "Lo felicito, pana. Ese trabajo quedó muy chévere, de verdad."
        case .greeting:
            line = "Epa, mi estimado. Aquí estamos, a la orden."
        case .free, nil:
            return ""
        }
        return guarded(line, raw: trimmed, fallback: "")
    }

    /// The same Humberto in English: courteous, seasoned, Spanish-shaped phrasing
    /// ("my friend", "with all respect", "please"). The accent is the voice's job; no
    /// phonetic spelling.
    static func humbertoEnglish(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Please, my friend, tell me what you need." }
        let fallback = "With all respect, my friend, tell me which part you need."
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "My friend, please, cut the power first. This is how we work safe."
        case .conduit:
            line = "My friend, do me the favor and pass me that conduit. Thank you."
        case .ladder:
            line = "Please, my friend, shift that ladder a little and leave it very firm."
        case .head:
            line = "Careful, my friend. Mind your head up there."
        case .wire:
            line = "My friend, do me the favor of bringing me a little more wire. Thank you."
        case .mess:
            line = "With all respect, this mess must be picked up. Let us leave the area in order."
        case .feeder:
            line = "Gentlemen, let us put that feeder in before lunch, please."
        case .breaker:
            line = "My friend, please let that breaker be. We will check it first."
        case .racks:
            line = "Those racks need a good cleaning. Let us do it properly, as it should be."
        case .hold:
            line = "Please keep this steady for me one moment, my friend. Just like that."
        case .compliment:
            line = "I congratulate you, my friend. That work is very well done, truly."
        case .greeting:
            line = "Good day, my friend. Here I am, at your service."
        case .free:
            line = "With all respect, my friend, what we must handle is \(voicedWords(cleaned))."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    // MARK: - Dre

    /// East Oakland / Bay Area slang, loud and profane (Trevor-approved): hella, finna, blood,
    /// bruh, fo shizzle, yadadamean, you feel me, the Town, slappin', mob, sick wid it, scrilla,
    /// go dumb, it's a wrap. Swearing lands on the situation or the listener, never a group.
    /// Natural phrasing, not caricature spelling, no real person.
    static func dre(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let known = dreKnown[fold(trimmed)] { return known }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Ay, blood, tell me what the fuck you need, fo shizzle." }
        let fallback = "Ay, bruh, run that back, what's the play, blood. Fo shizzle."
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Ay, blood, cut the motherfuckin' power first, fo shizzle. Shit's live, bruh, we ain't goin' dumb today."
        case .conduit:
            line = "Bruh, toss me that conduit real quick, mob. Hella quick, you feel me."
        case .ladder:
            line = "Ay, blood, scoot that damn ladder over and lock it in. Fo shizzle, it's all good in the hood."
        case .head:
            line = "Watch the dome, bruh, that shit up there is hella low. Keep it tight, blood."
        case .wire:
            line = "Ay, blood, more motherfuckin' wire, that's hella important. Mob, we finna be done by lunch."
        case .mess:
            line = "Bruh, whoever left this bullshit mess, clean that shit up. The Town don't play like that."
        case .feeder:
            line = "Ay, blood, quit choppin' it up and pull that damn feeder before lunch. Go hard in the paint, bruh."
        case .breaker:
            line = "Blood, leave that motherfuckin' breaker alone for real. Keep your hands off it, fo shizzle."
        case .racks:
            line = "Bruh, them racks lookin' hella nasty. Clean that shit, then it's a wrap."
        case .hold:
            line = "Ay, hold this for me real quick, blood. Steady, playa, fo shizzle."
        case .compliment:
            line = "Bruh, that shit slaps, you went dumb on it. Sick wid it, blood."
        case .greeting:
            line = "Ay, what's good, blood. The Town in the building, fo shizzle."
        case .free:
            line = "Ay, blood, handle \(voicedWords(cleaned)), hella quick. Fo shizzle, you feel me."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    private static let dreKnown: [String: String] = [
        "bring more wire": "[laughs] Ay, blood, bring me some more motherfuckin' wire, that's hella important, fo shizzle! Quit bullshittin', we finna be done by lunch, you feel me? It's all good in the hood.",
        "we need more wire": "[laughs] Ay, blood, bring me some more motherfuckin' wire, that's hella important, fo shizzle! Quit bullshittin', we finna be done by lunch, you feel me? It's all good in the hood.",
    ]

    // MARK: - Vernon

    /// Rural Granville, NY (Slate Valley) tradesman: vulgar yet erudite. Real swearing woven into
    /// precise, polysyllabic prose with dry Yankee-border understatement. Not NYC slang.
    /// Swearing lands on the situation, never a group. No real person.
    static func vernon(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let known = vernonKnown[fold(trimmed)] { return known }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Goddamn it, state your business plainly, and expeditiously." }
        let fallback = "Say that again, plainly, because I'll be damned if I follow it."
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Cut the goddamn power first, and I mean expeditiously. A live circuit is a deleterious bastard."
        case .conduit:
            line = "Procure that conduit and hand it over, would you. This job is a clusterfuck without it."
        case .ladder:
            line = "Move that goddamn ladder over and lock it in. I'd prefer not to remediate a fall."
        case .head:
            line = "Mind your head. That clearance is manifestly low, and it'll hurt like hell."
        case .wire:
            line = "Procure some more fucking wire, and expeditiously. The shortage is egregious."
        case .mess:
            line = "Whoever left this mess made an unconscionable clusterfuck of the place. Clean it up."
        case .feeder:
            line = "Pull that damn feeder before lunch. The delay is preposterous."
        case .breaker:
            line = "Leave that breaker alone, for Christ's sake. Hands off, and I mean it."
        case .racks:
            line = "Those racks look like shit. Remediate them, and then we're done."
        case .hold:
            line = "Hold this a moment, would you? Steady now, goddamn it."
        case .compliment:
            line = "That was damn fine work, and I'm not a magnanimous man by habit."
        case .greeting:
            line = "Well, hello. Come on in, there's work to be done."
        case .free:
            line = "Attend to \(voicedWords(cleaned)), and do it expeditiously, damn it."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    private static let vernonKnown: [String: String] = [
        "bring more wire": "Goddamn it, procure some more fucking wire, and expeditiously. The shortage is manifestly egregious, and I'll be damned if this bullshit job precipitously becomes a catastrophe over a few spools of copper. Bring it before supper.",
        "we need more wire": "Goddamn it, procure some more fucking wire, and expeditiously. The shortage is manifestly egregious, and I'll be damned if this bullshit job precipitously becomes a catastrophe over a few spools of copper. Bring it before supper.",
    ]

    // MARK: - Rene Boudreaux

    /// New Orleans, LA (Ninth Ward & Westbank) veteran electrician: gritty, vulgar working-class
    /// NOLA cadence woven naturally into jobsite English — no Cajun/Acadiana or tourist clichés.
    /// Swearing lands on the situation, never a group. No real person.
    static func rene(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let known = reneKnown[fold(trimmed)] { return known }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Look here, brah, speak up — I can't hear shit out here." }
        let fallback = "Say that again, dawg, 'cause I ain't followin' a goddamn word of that."
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Kill the goddamn power first, brah — don't play around a live panel."
        case .conduit:
            line = "Pass me that fucking conduit, podna, this bullshit run ain't bout to bend itself."
        case .ladder:
            line = "Move that goddamn ladder over and lock it in, dawg — ain't nobody tryin' to eat the banquette today."
        case .head:
            line = "Watch your goddamn head, brah! That low clearance is bout to knock you flat."
        case .wire:
            line = "Look here, brah — bring me some more goddamn wire. This bullshit panel ain't bout to wire itself in this heat."
        case .mess:
            line = "Who left this fucking mess all over the banquette? Clean that bullshit up, podna."
        case .feeder:
            line = "Pull that goddamn feeder before lunch, brah — we ain't sittin' on the neutral ground all day."
        case .breaker:
            line = "Keep your fucking hands off that breaker, dawg — leave it alone, fa real."
        case .racks:
            line = "Those racks look like straight-up shit, podna. Straighten that mess out before the inspector pass by."
        case .hold:
            line = "Hold this shit steady a second, brah — don't move a goddamn inch."
        case .compliment:
            line = "That's some damn fine work right there, dawg — handle that, ya heard me."
        case .greeting:
            line = "What's happenin', podna? Come on in, we bout to knock this goddamn job out."
        case .free:
            line = "Handle \(voicedWords(cleaned)), brah — get that goddamn thing done, ya heard me."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    private static let reneKnown: [String: String] = [
        "bring more wire": "Look here, brah — bring me some more goddamn wire. This bullshit panel ain't bout to wire itself in this heat, ya heard me.",
        "we need more wire": "Look here, brah — bring me some more goddamn wire. This bullshit panel ain't bout to wire itself in this heat, ya heard me.",
    ]

    // MARK: - Darlene Guidry

    /// New Orleans, LA (St. Claude & Bywater) street character: raspy, chain-smoking, cackling
    /// downtown NOLA / Yat degenerate — no Cajun/Acadiana clichés or cartoon spelling.
    /// Swearing lands on the situation, never a group. No real person.
    static func darlene(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let known = darleneKnown[fold(trimmed)] { return known }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Awright, dawlin', speak up — I can't hear shit out here." }
        let fallback = "Say that again, baby, 'cause I ain't caught a goddamn word of it."
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Kill that goddamn power first, baby — don't play around a live panel, I ain't lyin'."
        case .conduit:
            line = "Pass me that fucking conduit, dawlin', this bullshit run ain't bout to bend itself."
        case .ladder:
            line = "Move that goddamn ladder over and lock it in, boo — ain't nobody tryin' to eat the banquette today."
        case .head:
            line = "Watch your goddamn head, baby! That low clearance is bout to knock you flat."
        case .wire:
            line = "Awright, dawlin', bring me some more fucking wire — this bullshit panel ain't bout to wire itself, baby."
        case .mess:
            line = "Who left this fucking mess all over the banquette? Clean that bullshit up, boo."
        case .feeder:
            line = "Pull that goddamn feeder before lunch, brah — we ain't sittin' out here all day, I ain't lyin'."
        case .breaker:
            line = "Keep your fucking hands off that breaker, dawlin' — leave it alone, fa real."
        case .racks:
            line = "Those racks look like straight-up shit, baby. Fix that mess before somebody pass by and see it."
        case .hold:
            line = "Hold this shit steady a second, boo — don't move a goddamn inch."
        case .compliment:
            line = "Awright now, baby — that's some damn fine work right there, fa real."
        case .greeting:
            line = "Awright, dawlin', come on in — we bout to knock this goddamn job out."
        case .free:
            line = "Handle \(voicedWords(cleaned)), baby — get that goddamn thing done, I ain't lyin'."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    private static let darleneKnown: [String: String] = [
        "bring more wire": "Awright, dawlin', bring me some more fucking wire — this bullshit panel ain't bout to wire itself, baby, I ain't lyin'.",
        "we need more wire": "Awright, dawlin', bring me some more fucking wire — this bullshit panel ain't bout to wire itself, baby, I ain't lyin'.",
    ]

    // MARK: - Gen Z, Millennial, Gen X, Gen Alpha
    //
    // Workplace-clean generational voices for Spanish -> English. Style is flavor only:
    // the ask, the sentence type, and every detail stay. No profanity, no insults, nothing
    // about any group, never mean-spirited. Slang is exaggerated and written the way a
    // voice reads it aloud. Careful with leading words: the guard treats "No ..." or
    // "Don't ..." in the first clause as a negation, so those markers sit in a later sentence.

    /// Gen Z (Kaylee): upbeat, casual, current slang turned up (lowkey, highkey, no cap,
    /// it's giving, bussin, for real for real, slay, bet, say less).
    static func genZ(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Okay, tell me what you need, for real for real. No cap." }
        let fallback = "Okay, say that one more time, for real for real. No cap. I'm lowkey lost."
        let timing = trimmed.lowercased().contains("lunch") ? " before lunch" : ""
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Okay, the power needs to be cut first. No cap. That's highkey the move, for real for real."
        case .conduit:
            line = "Lowkey, pass me that conduit. No cap. It's giving handoff, for real for real. Bet."
        case .ladder:
            line = "Okay, slide that ladder over, for real for real. No cap. That would slay."
        case .head:
            line = "Okay, mind your head up there. No cap. That's highkey important, for real for real."
        case .wire:
            line = "Lowkey we are so short on wire. [laughs] No cap. It's giving empty-box, for real for real. Bring more. That would slay."
        case .mess:
            line = "Lowkey it's a mess in here. [sighs] No cap. It's giving chaos, for real for real. Not bussin."
        case .feeder:
            line = "Okay, that feeder needs to go in\(timing), for real for real. No cap. Say less, slay."
        case .breaker:
            line = "Okay, let that breaker be. No cap. That's highkey important, for real for real."
        case .racks:
            line = "Lowkey those racks need a clean. No cap. It's giving dusty, for real for real. Not bussin."
        case .hold:
            line = "Okay, keep this steady for a sec, for real for real. No cap. Bet, slay."
        case .compliment:
            line = "Lowkey you are so good at this. [laughs] No cap. That's highkey slay, for real for real."
        case .greeting:
            line = "Hey, hey, good to see you. Lowkey the best vibe, no cap, for real for real."
        case .free:
            line = "Okay, lowkey, \(voicedWords(cleaned)), for real for real. No cap. Say less."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    /// Millennial (Tyler): friendly and slightly ironic, 2010s internet phrasing turned up
    /// (literally, I can't even, adulting, totes, that's so random).
    static func millennial(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Okay so, honestly, tell me what you need. Totes." }
        let fallback = "Okay so, honestly, run that by me one more time. I can't even. Totes my bad."
        let timing = trimmed.lowercased().contains("lunch") ? " before lunch" : ""
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Okay, the power needs to be cut first, literally. I can't even. Totes the move."
        case .conduit:
            line = "Okay, pass me that conduit, honestly. Totes appreciated."
        case .ladder:
            line = "Okay, move that ladder over, literally. Totes appreciated."
        case .head:
            line = "Okay, mind your head up there, literally. I can't even with that clearance."
        case .wire:
            line = "Okay so we're literally out of wire and I can't even. [chuckles] That's so random. Totes need more. Adulting is a lot today."
        case .mess:
            line = "Okay, it's literally a mess in here. [chuckles] I can't even. That's so random."
        case .feeder:
            line = "Honestly, that feeder needs to go in\(timing). I can't even. Totes adulting over here."
        case .breaker:
            line = "Okay, let that breaker be, literally. Totes important."
        case .racks:
            line = "Honestly, those racks need a good clean, literally. I can't even."
        case .hold:
            line = "Okay, keep this steady for a second, honestly. Totes appreciated."
        case .compliment:
            line = "Honestly, you're literally so good at this. [chuckles] I can't even. Totes."
        case .greeting:
            line = "Hey, honestly, good to see you. That's so random and I love it. Totes."
        case .free:
            line = "Okay so, literally, \(voicedWords(cleaned)). I can't even. Totes."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    /// Gen X (Gary): dry, sarcastic, unbothered 80s and 90s phrasing turned up
    /// (whatever, meh, back in my day, as if).
    static func genX(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Yeah, tell me what you need. Whatever." }
        let fallback = "Yeah, say that once more for me. Whatever works. Meh."
        let timing = trimmed.lowercased().contains("lunch") ? " before lunch" : ""
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Yeah, the power needs to be cut first. As if that's optional. Whatever, just do it."
        case .conduit:
            line = "Yeah, pass me that conduit. Back in my day we didn't have to ask twice. Meh."
        case .ladder:
            line = "Yeah, shift that ladder over. Whatever works. Meh."
        case .head:
            line = "Yeah, mind your head up there. Back in my day we learned that once. Take it easy."
        case .wire:
            line = "Yeah, we're short on wire. [sighs] As if that wasn't obvious. Bring some more. Back in my day this just showed up. Whatever."
        case .mess:
            line = "Yeah, it's a mess in here. [sighs] Not my problem who left it, but it still needs a clean. Meh."
        case .feeder:
            line = "Yeah, that feeder needs to go in\(timing). Back in my day this was simple. Whatever."
        case .breaker:
            line = "Yeah, let that breaker be. As if you needed a reminder. Take it easy."
        case .racks:
            line = "Yeah, those racks need a clean. Whatever, it happens. Meh."
        case .hold:
            line = "Yeah, keep this steady for a sec. Been there. Appreciate it."
        case .compliment:
            line = "Yeah, you're pretty good at this. Back in my day that took years."
        case .greeting:
            line = "Hey. Good to see you. Whatever. Take it easy."
        case .free:
            line = "Yeah, so, \(voicedWords(cleaned)). As if that's new. Whatever."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    /// Gen Alpha (Jaxon): bright, earnest, current kid internet slang turned up
    /// (skibidi, sigma, rizz, Ohio, aura points, for real for real). Strictly workplace-clean.
    static func genAlpha(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let cleaned = scrub(trimmed)
        guard !cleaned.isEmpty else { return "Okay, tell me what you need, for real for real. No cap." }
        let fallback = "Okay, say that one more time, that's so Ohio. No cap. I'm losing aura points."
        let timing = trimmed.lowercased().contains("lunch") ? " before lunch" : ""
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "Okay, the power needs to be cut first. No cap. That's a sigma move, for real for real."
        case .conduit:
            line = "Pass me that conduit. No cap. That's a little fanum tax, for real for real. Sigma."
        case .ladder:
            line = "Okay, slide that ladder over. No cap. That's plus aura points, for real for real."
        case .head:
            line = "Okay, mind your head up there. No cap. Hitting that would be so Ohio. Keep the aura, for real for real."
        case .wire:
            line = "We are out of wire, that is so Ohio. [laughs] No cap. That's minus aura points. Grab some more and that's a sigma move, for real for real."
        case .mess:
            line = "It's a mess in here. [laughs] No cap. That's so skibidi. That's minus aura points, for real for real."
        case .feeder:
            line = "Okay, that feeder needs to go in\(timing). No cap. That's a sigma move, for real for real."
        case .breaker:
            line = "Okay, let that breaker be. No cap. Touching it would be so Ohio, for real for real."
        case .racks:
            line = "Those racks need a clean. No cap. That's so Ohio. Plus aura points if we clean them, for real for real."
        case .hold:
            line = "Okay, keep this steady for a sec. No cap. That's rizz, for real for real."
        case .compliment:
            line = "You are so good at this. [laughs] No cap. That's insane rizz. Plus aura points, for real for real. Sigma."
        case .greeting:
            line = "What's good. Six seven. Good to see you, no cap, for real for real."
        case .free:
            line = "Okay, \(voicedWords(cleaned)). No cap. That's a sigma move, for real for real."
        case nil:
            line = fallback
        }
        return guarded(line, raw: trimmed, fallback: fallback)
    }

    // MARK: - Tito

    /// Cuban jobsite rewrite. The ask stays. Slurs are still scrubbed and never echoed.
    /// Constant Cuban jobsite profanity and personal insults at the listener and his work
    /// (Trevor-approved). Hard limit: never a slur aimed at a group.
    static func tito(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let key = fold(trimmed)
        if let known = titoKnown[key] { return known }
        let scrubbed = scrub(trimmed)
        if scrubbed.isEmpty {
            return "Asere, dime qué carajo necesitas en la obra, coño, cabrón."
        }
        // A2: no .free template. Unmatched or rejected text is empty so callers use the translation.
        let line: String
        switch CrewRewriteGuard.intent(trimmed) {
        case .cutPower:
            line = "¡Asere, corta esa pinga de corriente ahora mismo, coño! Me cago en Dios, que nos fríes a todos, guanajo."
        case .conduit:
            line = "Acere, pásame ese conduit de una vez, cojones. Me cago en tu madre, comemierda, que lo necesito ya."
        case .ladder:
            line = "Mi hermano, mueve esa escalera y déjala firme, cabrón. Dale, singao, que te vas a partir la pinga."
        case .head:
            line = "Ojo con la cabeza, asere, coño. Te me partes el coco ahí arriba y te mato, estúpido."
        case .wire:
            line = "¡Asere, tráeme más cable, coño! ¿Qué tú haces parado ahí, comemierda? ¡Dale, que esto no se hace solo, me cago en tu madre!"
        case .mess:
            line = "¿Quién dejó esta clase de mierda aquí, asere? Recógelo ya, hijo de puta, mamalanga."
        case .feeder:
            line = "¡Chico, deja la habladera y mete ese alimentador antes del almuerzo, coño! Dale, comemierda, me cago en tu madre."
        case .breaker:
            line = "Mi hermano, deja ese breaker quieto, cojones. Me cago en Dios, guanajo, quieto ahí."
        case .racks:
            line = "Asere, esos racks están en candela, qué clase de mierda. Límpialos ya, cabrón, coño."
        case .hold:
            line = "Chico, sostén eso un momento, coño. Firme ahí, singao, o te mando pa' la pinga."
        case .compliment:
            line = "¡Tremendo trabajo, asere, coño! Esto te quedó de pinga, cabrón."
        case .greeting:
            line = "¿Qué bolá, asere? Aquí estoy, pinchando, coño, cabrón."
        case .free, nil:
            return ""
        }
        return guarded(line, raw: trimmed, fallback: "")
    }

    private static let titoKnown: [String: String] = [
        "kill the power": "¡Asere, corta esa pinga de corriente ahora mismo, coño! Me cago en Dios, que nos fríes a todos, guanajo.",
        "corta la corriente": "Acere, la corriente córtala ya, coño, con cuidado, comemierda.",
        "hand me that conduit": "Acere, pásame ese conduit de una vez, cojones. Me cago en tu madre, comemierda, que lo necesito ya.",
        "move the ladder": "Mi hermano, mueve esa escalera y déjala firme, cabrón. Dale, singao, que te vas a partir la pinga.",
        "watch your head": "Ojo con la cabeza, asere, coño. Te me partes el coco ahí arriba y te mato, estúpido.",
        "we need more wire": "¡Asere, tráeme más cable, coño! ¿Qué tú haces parado ahí, comemierda? ¡Dale, que esto no se hace solo, me cago en tu madre!",
        "who left this mess": "¿Quién dejó esta clase de mierda aquí, asere? Recógelo ya, hijo de puta, mamalanga.",
        "bring more wire": "¡Asere, tráeme más cable, coño! ¿Qué tú haces parado ahí, comemierda? ¡Dale, que esto no se hace solo, me cago en tu madre!",
        "hola": "¿Qué bolá, asere? Aquí estoy, pinchando, coño, cabrón.",
        "stop talking and get that feeder in before lunch": "¡Chico, deja la habladera y mete ese alimentador antes del almuerzo, coño! Dale, comemierda, me cago en tu madre.",
    ]

    // MARK: - Shared

    /// Pull the real ask out of greetings and "I need you to…" wrappers.
    static func extractAsk(_ raw: String) -> String {
        var text = scrub(raw)
        if text.isEmpty { return "" }
        text = text.replacingOccurrences(of: "kill the ", with: "cut the ", options: .caseInsensitive)
        text = text.replacingOccurrences(of: "kill ", with: "cut ", options: .caseInsensitive)
        var lower = text.lowercased()
        let prefixes = [
            "hi i need you to ", "hey i need you to ", "hello i need you to ",
            "hi i want you to ", "hey i want you to ",
            "hi i need you ", "hey i need you ",
            "i need you to ", "i want you to ", "i need you ", "i want you ",
            "i need to ", "i want to ",
            "can you please ", "could you please ", "would you please ",
            "can you ", "could you ", "would you ", "will you ",
            "please ", "hi ", "hey ", "hello ",
            "and ",
        ]
        var changed = true
        while changed {
            changed = false
            lower = text.lowercased()
            for prefix in prefixes {
                if lower.hasPrefix(prefix) {
                    text = String(text.dropFirst(prefix.count))
                    changed = true
                    break
                }
            }
        }
        lower = text.lowercased()
        if lower.hasPrefix("stop talking and ") {
            text = String(text.dropFirst("stop talking and ".count))
        }
        while let last = text.last, ".!?".contains(last) { text.removeLast() }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.first else { return "" }
        return String(first).lowercased() + text.dropFirst()
    }

    fileprivate static func scrub(_ raw: String) -> String {
        var text = raw
        let phrases = [
            "shut your mouth", "shut up", "fuck you", "screw you", "piss off", "go to hell",
        ]
        for phrase in phrases {
            text = text.replacingOccurrences(of: phrase, with: " ", options: .caseInsensitive)
        }
        let parts = text.split { character in
            character.isWhitespace || character.isPunctuation
        }
        let kept = parts.map(String.init).filter { token in
            !blockedTokens.contains(token.lowercased())
        }
        return kept.joined(separator: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Insults and slurs. Dropped so a rewrite cannot echo them.
    private static let blockedTokens: Set<String> = [
        "fuck", "fucking", "fuckin", "fucker", "fucked", "shit", "shitty", "bullshit",
        "bitch", "bastard", "asshole", "ass", "damn", "damned", "dammit", "crap",
        "idiot", "idiots", "stupid", "dumb", "moron", "retard", "retarded",
        "dick", "cock", "piss", "pissed", "whore", "slut", "hell",
        "nigger", "nigga", "spic", "chink", "kike", "fag", "faggot", "tranny", "wetback",
        "maricon", "maricón", "mayate", "sudaca",
    ]

    static func fold(_ raw: String) -> String {
        var text = raw.lowercased()
        let drop = CharacterSet.punctuationCharacters.union(.symbols)
        text = text.unicodeScalars.filter { !drop.contains($0) }.map(String.init).joined()
        return text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func rotate(_ key: String, _ count: Int) -> Int {
        guard count > 0 else { return 0 }
        var hash: UInt64 = 5381
        for byte in key.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return Int(hash % UInt64(count))
    }
}

/// Decides whether a crew template may stand in for a line.
/// `intent` matches whole words on folded text. Substring hits (`overhead`, `track`, `Household`) do not count.
public enum CrewRewriteGuard {
    enum Intent: Equatable {
        case cutPower
        case conduit
        case ladder
        case head
        case wire
        case mess
        case feeder
        case breaker
        case racks
        case hold
        case compliment
        case greeting
        /// No keyword. English crew may add a short opener. Tito returns empty (A2).
        case free
    }

    /// Word-boundary intent on folded text. Nil when a template would be unsafe.
    static func intent(_ text: String) -> Intent? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if isQuestion(trimmed) { return nil }
        let scrubbed = CrewDialectRewrite.scrub(trimmed)
        if scrubbed.isEmpty { return .free }
        let folded = CrewDialectRewrite.fold(scrubbed)
        let words = folded.split(whereSeparator: { $0.isWhitespace })
        if words.count > 12 { return nil }
        // Fold the original so "Don't" stays one token. scrub() would split it on the apostrophe.
        if hasCommandNegation(trimmed) { return nil }
        if hasOpposingPowerPolarity(folded) { return nil }

        var found: [Intent] = []
        if isDeenergizePower(folded) { found.append(.cutPower) }
        let patterns: [(Intent, String)] = [
            (.conduit, #"\bconduits?\b"#),
            (.ladder, #"\b(ladders?|escaleras?)\b"#),
            (.head, #"\b(head|cabeza)\b"#),
            (.wire, #"\b(wires?|alambres?|cables?)\b"#),
            (.mess, #"\b(mess|messes|desorden)\b"#),
            (.feeder, #"\b(feeders?|aliment\w*)\b"#),
            (.breaker, #"\bbreakers?\b"#),
            (.racks, #"\bracks?\b"#),
            (.hold, #"\bhold\b"#),
        ]
        for (intent, pattern) in patterns where matches(pattern, in: folded) {
            found.append(intent)
        }
        if matches(#"\b(good at|so good|great at)\b|\byou are\b.*\bgood\b|\byou ?re\b.*\bgood\b"#, in: folded) {
            found.append(.compliment)
        }
        if found.count > 1 { return nil }
        // The word alone is not the request: "turn off the breaker" is not "leave the breaker alone".
        if let only = found.first { return isWholeRequest(only, folded) ? only : .free }
        if folded == "hola" || folded == "hi" || folded == "hey" || folded == "hello" {
            return .greeting
        }
        return .free
    }

    /// Words that change nothing about a request, dropped before it is compared.
    private static let filler: Set<String> = [
        "hey", "hi", "hello", "please", "okay", "ok", "just", "now", "guys", "man", "buddy", "you", "and", "all",
        "the", "that", "this", "those", "these", "a", "an", "my", "your", "over",
        "oye", "por", "favor", "ahora", "ya", "ese", "esa", "esos", "esas", "este", "esta", "el", "la", "los", "las", "tu", "su",
    ]

    /// True when the sentence says what the stock line says, and nothing else.
    private static func isWholeRequest(_ intent: Intent, _ folded: String) -> Bool {
        let ask = folded.replacingOccurrences(of: #"\b(i|we) (need|want) you to "#, with: "", options: .regularExpression)
        let core = ask.split(separator: " ").map(String.init).filter { !filler.contains($0) }.joined(separator: " ")
        switch intent {
        case .cutPower:
            return matches(#"^(kill|cut|disconnect|cut off|shut off|turn off|switch off) power( first)?$"#, in: core)
                || matches(#"^(cut|shut|turn|switch) power off( first)?$"#, in: core)
                || matches(#"^(corta|corte|corten|cortar|apaga|apague|apagar|mata|matar|desconecta|desconectar) corriente$"#, in: core)
        case .conduit:
            return matches(#"^(hand|pass|give|bring|toss|throw|grab) (me|us) conduit$"#, in: core)
                || matches(#"^(p[aá]same|p[aá]seme|p[aá]sanos|dame|deme|tr[aá]eme) conduit$"#, in: core)
        case .ladder:
            return matches(#"^(move|shift|scoot|slide|mueve|mueva|muevan|corre) (ladder|escalera)$"#, in: core)
        case .head:
            return matches(#"^(watch|mind) head( up there| up here)?$"#, in: core)
                || matches(#"^(cuidado con|ojo con|cuida) cabeza$"#, in: core)
        case .wire:
            return matches(#"^((we|i) need|need|bring|bring me|bring us|get me|get us|give me) more wires?$"#, in: core)
                || matches(#"^(necesitamos|tr[aá]eme|tr[aá]enos|trae|falta|hace falta) (m[aá]s )?(cables?|alambres?)$"#, in: core)
        case .mess:
            return matches(#"^(someone|somebody) left mess( here)?$|^clean up mess$|^clean mess up$"#, in: core)
                || matches(#"^(limpia|limpien|recoge|recojan) desorden$"#, in: core)
        case .feeder:
            // The stock lines all say "before lunch".
            return matches(#"^(stop talking )?(get|pull|land|put|bring) feeder in before lunch$"#, in: core)
        case .breaker:
            return matches(#"^(leave|let) breaker (alone|be)$|^deja breaker (quieto|en paz)$"#, in: core)
        case .racks:
            return matches(#"^(clean|clean up|limpia|limpien) racks?$|^clean racks? up$"#, in: core)
        case .hold:
            // "Hold on", "hold up" and a bare "hold" mean wait.
            return matches(#"\bhold (this|that|these|those)( steady| still)?( for me)?( for a (second|sec|minute|moment))?( please)?$"#, in: folded)
        case .compliment:
            return !matches(#"\bgood to\b"#, in: folded)
        case .greeting, .free:
            return true
        }
    }

    /// Persona wording must not flip polarity, negation, or question-ness against the translation.
    public static func isConsistent(translation: String, persona: String) -> Bool {
        if hasCommandNegation(translation) != hasCommandNegation(persona) { return false }
        if isQuestion(translation) != isQuestion(persona) { return false }
        switch (powerPolarity(translation), powerPolarity(persona)) {
        case (.deenergize, .energize), (.energize, .deenergize):
            return false
        default:
            return true
        }
    }

    private enum PowerPolarity {
        case deenergize
        case energize
    }

    private static let powerWord = #"\b(power|corriente)\b"#
    private static let deenergizeWord = #"\b(kill|kills|killed|killing|cut|cuts|cutting|corta|corte|cortes|corten|cortar|apaga|apagar|desconecta|desconectar|disconnect|disconnects|off|mata|matar)\b"#
    private static let energizeWord = #"\b(on|prende|prender|enciende|encender|energize|energizes|restore|restores)\b"#

    private static let negationTokens: Set<String> = [
        "dont", "never", "not", "no", "cant", "cannot", "nunca", "jamas", "jamás",
    ]

    private static let questionStarters: Set<String> = [
        "is", "are", "was", "were", "am", "do", "does", "did",
        "can", "could", "would", "will", "shall", "should",
        "what", "who", "whom", "whose", "where", "why", "how", "which",
        "donde", "que", "qué", "como", "cómo", "cual", "cuál", "quien", "quién",
    ]

    /// `cutPower` only when the power words are a deenergize, not a restore.
    private static func isDeenergizePower(_ folded: String) -> Bool {
        guard matches(powerWord, in: folded) else { return false }
        return matches(deenergizeWord, in: folded) && !matches(energizeWord, in: folded)
    }

    /// Energize (or mixed energize + deenergize) on a power line. Not a cut template.
    private static func hasOpposingPowerPolarity(_ folded: String) -> Bool {
        guard matches(powerWord, in: folded) else { return false }
        return matches(energizeWord, in: folded)
    }

    private static func powerPolarity(_ text: String) -> PowerPolarity? {
        let folded = CrewDialectRewrite.fold(text)
        guard matches(powerWord, in: folded) else { return nil }
        let de = matches(deenergizeWord, in: folded)
        let en = matches(energizeWord, in: folded)
        if de && !en { return .deenergize }
        if en && !de { return .energize }
        return nil
    }

    /// Command negation near the start of the first sentence. Later flavor ("Don't get your knickers…") does not count.
    private static func hasCommandNegation(_ text: String) -> Bool {
        let folded = CrewDialectRewrite.fold(firstClause(text))
        let tokens = folded.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if tokens.count >= 2 && tokens[0] == "do" && tokens[1] == "not" { return true }
        let window = Array(tokens.prefix(6))
        if window.contains(where: { negationTokens.contains($0) }) { return true }
        // scrub() splits the apostrophe in "Don't" / "can't" before fold can join them.
        for index in window.indices.dropLast() where window[index + 1] == "t" {
            if window[index] == "don" || window[index] == "can" || window[index] == "won" {
                return true
            }
        }
        return false
    }

    private static func isQuestion(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("?") || trimmed.contains("¿") { return true }
        let folded = CrewDialectRewrite.fold(firstClause(trimmed))
        guard let first = folded.split(whereSeparator: { $0.isWhitespace }).first else { return false }
        return questionStarters.contains(String(first))
    }

    private static func firstClause(_ text: String) -> String {
        var rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = rest.first, "¡¿".contains(first) {
            rest.removeFirst()
        }
        rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
        let end = rest.firstIndex(where: { ".!?".contains($0) }) ?? rest.endIndex
        return String(rest[..<end])
    }

    private static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
