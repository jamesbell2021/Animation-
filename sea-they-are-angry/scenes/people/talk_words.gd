class_name TalkWords
extends RefCounted
## What the seven of Kirkhaven say when a keeper stops to talk (docs/STORY.md, "What the
## seven have to tell"). Plain words, short lines: each is one line of the strip at the
## foot of the screen. How a conversation runs is in Talk.

## The first time.
const FIRST := {
	"baird": "You'll be one of the keepers. Alasdair Baird. The kirk's open to you, whatever you believe.",
	"rennie": "Isla Rennie, from the chandler's. If it's rope, paint or paraffin you want, I've got it. If it's good news, try next door.",
	"coull": "Sandy Coull. I look after the ice plant, and the generator, and anything else in this town that's older than I am.",
	"duthie": "Morag Duthie. I've The Creel, and you've a slate in it, the three of you up my stairs. We'll say no more about that just now.",
	"buchan": "Jean Buchan, district nurse. Are you hurt? No? Then stand up straight, you're worrying people.",
	"geddes": "Geddes, harbour master. You'll sign in and out like anybody else. The book's in the office. No, I'm serious.",
	"main": "Peter Main. I do the nets. I'm not much of a talker.",
}
## And after that.
const AGAIN := {
	"baird": ["Still standing, then. Good.", "I was counting heads. I do it without meaning to, now.", "You've the look of someone who hasn't slept. So have we all."],
	"rennie": ["Mind the crates. I'm still stock-taking. Daft, isn't it?", "If it isn't nailed down, I've counted it. If it is, I've counted the nails.", "You look like you want something. Everybody does. Go on."],
	"coull": ["She's running rough. The generator, I mean. I'm about the same.", "Don't lean on that. Well, it's all right. But don't.", "Listen. Hear that? That's a good bearing. You learn to like it."],
	"duthie": ["You'll have had nothing to eat. Don't tell me you have, I can see you.", "I've locked up the whisky. Not from them. From us.", "I keep listening for the bell on the door. Thirty years of that bell going."],
	"buchan": ["Let me see your hands. Hm. You'll live.", "If you're going to bleed, come and do it near me.", "Eat something. That's not advice, it's a prescription."],
	"geddes": ["Tide's on the turn. Something's got to be.", "Nineteen years, and nothing ever came into this harbour without my say-so until this week.", "My chest's bad. Don't tell the nurse."],
	"main": ["Mm.", "It's only mending. You find the hole and you work round it.", "If you want something held, I can hold it."],
}
## Stopped in the street with something behind them.
const HURRIED := ["What? What is it?", "Is it clear? Which way?", "Don't stop here. Say it quick!", "I'm going, I'm going!"]
## The last day on the rock.
const LAST := {
	"baird": "Tonight, then. I've nothing to say to you that you don't know.",
	"rennie": "I've left a page in the book for tonight. I'd like to be the one who fills it in.",
	"coull": "Everything that turns is greased. Everything that burns is full. That's me done.",
	"duthie": "I've made too much stew, on purpose. Somebody's to be left to eat it.",
	"buchan": "I've laid out every dressing I have. I'd like to put them all away again in the morning.",
	"geddes": "It'll come up off the holm side. It did the last time.",
	"main": "I'm not scared. That's a lie. I'm coming anyway.",
}
## When one of the others has been lost (%s: their name).
const MOURN := {
	"baird": "%s is gone. I've nobody to bury, again. I'm getting good at it, God forgive me.",
	"rennie": "I've written %s in the book, and I've left the account open.",
	"coull": "I keep thinking I hear %s on the stair.",
	"duthie": "I poured one for %s, and then I stood there like a fool with it in my hand.",
	"buchan": "There was nothing I could do for %s. I've gone over it and over it, and there was nothing. It doesn't help.",
	"geddes": "%s went out without signing the book. I've signed for them.",
	"main": "%s gave me a net to mend on the Monday. It's done. I don't know what to do with it.",
}

## What each of them has to tell, in four parts: the first three open one a day in the
## town, the last on the rock. "ask" is what the keeper says; "needs" names another of
## the seven who must be living, else "or" is said instead.
const STORY := {
	"baird": [
		{"ask": "How long have you been here?", "say": [
			"Twenty-two years. I came for the one winter, to fill in for a man with a bad chest.",
			"The first week, I buried a boat's crew. Five stones, and nobody under any of them. After that I couldn't very well leave."]},
		{"ask": "Nobody under the stones?", "say": [
			"There are thirty-one in the kirkyard like that. The sea doesn't give them back. We put up the name, and we sing, and we go home.",
			"Last night one came up the slip in a gansey I knew. His mother knitted it. I read the service over him in 1979."]},
		{"ask": "What do you tell the others?", "say": [
			"That the doors are good oak. That's true. That the lamps will be lit. That's up to you.",
			"I don't tell them who I've seen out there. Some of them had husbands."]},
		{"ask": "Do you still believe?", "say": [
			"I believe in a barred door, and in whoever's standing in front of it.",
			"I used to think your lamp was a kind of sermon. I had it the wrong way round. The sermon was only ever a kind of lamp."]},
	],
	"rennie": [
		{"ask": "Is the shop yours?", "say": [
			"My father's. I was in Aberdeen, selling pipe to the rigs, and doing very well. Then he died, and I came home for a week to shut the place up.",
			"That was nine years ago."]},
		{"ask": "Why did you stay?", "say": [
			"I found his book. Every boat that was ever lost still had its account open. Rope, tar, two pair of gloves. He never crossed one out.",
			"I thought, I'll just get that straightened. Then somebody came in for a tin of paint."]},
		{"ask": "What's in the book now?", "say": [
			"Everything you've used. Every board and every nail, with the date.",
			"It isn't so I can charge you. It's so that somebody can read it, after, and know what it took."]},
		{"ask": "Did you bring the book?", "say": [
			"It's under my bunk, in oilskin. I've a page for each of us.",
			"The boats' accounts are still open, all of them. I've decided he was right. You don't close it until they're home."]},
	],
	"coull": [
		{"ask": "Were you always an engineer?", "say": [
			"Twenty years at sea, below the waterline. You never see a thing down there. You do it all by ear.",
			"I came ashore because I'd got so I could hear the sea through the plates. It sounded like it was listening back."]},
		{"ask": "Did you see them fit the clock?", "say": [
			"See them? I fitted it. Forty pounds, cash in hand, from a laddie with a clipboard.",
			"It was a good wee mechanism. I tested it three times, and it never stuck once."]},
		{"ask": "It wasn't your fault.", "say": [
			"It was a ten-pence cam, and the salt got into it. Any one of you would have seen that, and wiped it with your thumb.",
			"That's all a keeper ever was, to the Board. A thumb. Well. I know what a thumb's worth now."]},
		{"ask": "What did you do with the forty pounds?", "say": [
			"I've got it yet. It's in my jacket. I meant to put it in the plate on the Sunday, and then there wasn't a Sunday.",
			"When this is done, I'm going to find that laddie and give him it back. One note at a time."]},
	],
	"duthie": [
		{"ask": "It's quiet, without the fleet.", "say": [
			"It's been quiet since the herring went. You could walk over the harbour on the boats, once.",
			"My Dougie's was the Guiding Star. Blue, with a white line. She went out on the third of November, 1971."]},
		{"ask": "Whose is the glass on the top shelf?", "say": [
			"You noticed. Upside down, so the dust doesn't get in. Nobody drinks out of it and nobody asks.",
			"You did, mind. That's all right. Most folk wait until they're leaving."]},
		{"ask": "Did anybody come back off her?", "say": [
			"One. Peter Main, that mends the nets. Sixteen, and his hair as black as a crow. They found him eleven miles out, holding on to a fish box, and it was white.",
			"He's never told me what happened. Every third of November he comes in, has a half, looks at the glass, and goes home. I've never pushed him."]},
		{"ask": "Did Peter ever tell you?", "needs": "main", "say": [
			"Last night. He sat on the end of my bunk and said all of it, like somebody putting down something heavy.",
			"Dougie put him on that box. Sixteen years, the daft boy, thinking I'd sooner have had it the other way round."],
		"or": [
			"No. He never did, and I never asked, and now I can't.",
			"I think I knew, though. I think I've always known what Dougie would have done."]},
	],
	"buchan": [
		{"ask": "Have you been nursing here long?", "say": [
			"Since 1961. Half this town, mine was the first face they saw. I've slapped most of them since, one way or another.",
			"You don't get many strangers. That's why I remember the man in February."]},
		{"ask": "What man in February?", "say": [
			"He was sitting on my step at six in the morning, soaked through. No boat missing. Nobody looking for him. I put him by the fire and took his temperature.",
			"I took it three times. It was the same as the sea."]},
		{"ask": "What happened to him?", "say": [
			"He never spoke. He watched the window, and every time the harbour light came round, he shut his eyes.",
			"The third night, I fell asleep. There was a wet line down the road to the slip. I should have told somebody. What would I have said?"]},
		{"ask": "Would you know him again?", "say": [
			"He was on the quay, the night we left. I'd have known him anywhere. I'd cut his hair.",
			"The light came round and got him, and he looked straight at me. I'll swear to you, he was glad of it."]},
	],
	"geddes": [
		{"ask": "Have you always been on this coast?", "say": [
			"Born up that wynd. I was fourteen when they wired off the holm, out by your rock, and put men in it.",
			"Germans, Italians, a professor or two. I took the bread out to them on the supply boat. Tuesdays and Fridays."]},
		{"ask": "What were they like, the men on the holm?", "say": [
			"Homesick. One of them carved me a boat out of a bed leg. They kept a wee garden, and they kept those huts like a ship.",
			"Then the autumn of 1944, they stopped asking me for tobacco. They wanted diesel. Diesel and lamp glass, as much as we could carry."]},
		{"ask": "What happened to them?", "say": [
			"In the May we went out to bring them home. The wire was all new. I asked what had become of the old wire, and nobody would look at me.",
			"Two hundred and six in my book, going out to that camp. A hundred and sixty-one coming back. The Navy took the book off me. I'd already copied it."]},
		{"ask": "Had you been back here since?", "say": [
			"Never once. Forty-two years I sent every boat wide of this holm, and I never said why. They thought I was fussy about the rocks.",
			"I had the names in my jacket when we came over. I read them out, the first night, when you were all asleep. It seemed only polite."]},
	],
	"main": [
		{"ask": "Do you not go out on the boats?", "say": [
			"No.",
			"I did. The one trip. I mend for them that go."]},
		{"ask": "What happened, on the one trip?", "say": [
			"The Guiding Star. We shot the net at two in the morning and it came up light. Then it came up heavy.",
			"Then the boat stopped, like she'd run on to sand. There was four hundred feet under us. I don't want to say the next bit."]},
		{"ask": "You don't have to tell me.", "say": [
			"It had hold of her from underneath. I was in the water, and something had me by the leg, and it was only waiting.",
			"Then the light came round. Yours, off the rock. Eleven miles, just a flicker. And it let go. That's all I know about it. It let go when the light came round."]},
		{"ask": "Have you told Morag?", "needs": "duthie", "say": [
			"Dougie put me on the fish box. He could have had it. Sixteen years I've been trying to say that to her.",
			"She hit me. Then she made me a piece and jam. I'll be there, the last night. I want it to see me."],
		"or": [
			"No. I had sixteen years, and it was four doors along the quay.",
			"Dougie put me on the fish box. He could have had it. You're the first I've said it to. I'll be there, the last night. I want it to see me."]},
	],
}

## What the keeper says to send them somewhere, and what each says to it.
const ORDERS := {
	"kirk": "Get to the kirk",
	"home": "Away home",
	"follow": "Come with me",
	"stay": "Wait here",
	"boat": "Get to the boat!",
	"hut": "Get indoors",
	"camp": "Back to your place",
}
const REPLIES := {
	"baird": {"kirk": "I'll have the candles lit. Don't be long yourselves.", "home": "Very well. I'll hear the bell.",
		"follow": "Lead on. I can hold a lantern, if I can't hold much else.", "stay": "I'll wait. I've had the practice.",
		"boat": "God keep you. And hurry up!", "hut": "I'll sit with them. Knock when it's over.", "camp": "As you like. Mind the bridge."},
	"rennie": {"kirk": "Fine. But I'm bringing the cash box.", "home": "Back to the counter, then.",
		"follow": "All right. I'll carry the nails. You do the hammering.", "stay": "Here? Fine. Don't forget where you left me.",
		"boat": "I've got the book. I've got the book. I'm going!", "hut": "Door shut, bar down. I know.", "camp": "Good. There's a shelf wants seeing to."},
	"coull": {"kirk": "If she coughs, it's the fuel line. Thump it.", "home": "Back to it, then. You'll hear me swearing.",
		"follow": "Right you are. Show me what's broken.", "stay": "I'll see if there's anything here worth fixing.",
		"boat": "Leave the generator running. It's the last thing she'll do for us.", "hut": "I'll be by the stove, with one ear out.", "camp": "I was wanting to look at that generator."},
	"duthie": {"kirk": "I'll take the soup up with me. There'll be folk needing it.", "home": "Good. I've left something on the stove.",
		"follow": "Just let me get my coat. No. Never mind the coat.", "stay": "Don't be long. It gets cold, standing.",
		"boat": "I'm not looking back at it. Don't let me look back.", "hut": "I'll put the kettle on. What else would I do?", "camp": "That pot'll have caught by now."},
	"buchan": {"kirk": "I'll be where the hurt ones are going to be. Go on.", "home": "Send me anyone who's bleeding.",
		"follow": "I'm quicker than I look. Go on.", "stay": "Five minutes. Then I'm coming to look for you.",
		"boat": "I'll not sit down till you're on that pier. So don't dawdle!", "hut": "I'll get the bunks ready. Try not to need one.", "camp": "I've bandages to roll."},
	"geddes": {"kirk": "I'm going, I'm going. A harbour master doesn't run.", "home": "About time. That office doesn't mind itself.",
		"follow": "Slowly, then. I've a chest.", "stay": "I'll watch the water. I've done little else.",
		"boat": "Nineteen years, and I never once left before the last boat.", "hut": "It's damp in there. All right, all right.", "camp": "Good. My feet are wet."},
	"main": {"kirk": "Aye. All right.", "home": "I'll be at the nets.",
		"follow": "I'll hold the other end.", "stay": "Mm-hm.",
		"boat": "I can't... Aye. All right. I'm going.", "hut": "Going.", "camp": "Aye."},
}

## Nurse Buchan, asked to see to a keeper (once a day).
const PATCH_ASK := "Can you see to this?"
const PATCH_SAY := "Sit. Hold that. No, tighter than that. There. You're welcome."
const PATCH_DONE := "I've seen to you once today. The rest is up to you."
## "What do you make of it?" opens what they know of how things stand (Talk.news).
const NEWS_ASK := "How do things stand?"

## "Seen anything odd?": what each of them has noticed and not gone to look at, by the find
## it's a word about (Finds), said only until somebody's found it.
const ODD_ASK := "Seen anything odd lying about?"
const ODD := {
	# Kirkhaven
	"star_town": {
		"duthie": "Peter has a fish box round the side of the net loft that he sits on. He'll not say what it is. He goes red if you look at it.",
		"baird": "There's a box by the net loft with a boat's number on it. I know the number. I've read it out."},
	"carved_town": {
		"geddes": "I had a wee boat once, that a man on the holm made for me. It's behind the office. I don't know why I'm telling you.",
		"main": "Geddes keeps something behind his office. He goes and looks at it when he thinks there's nobody about."},
	"kept_town": {
		"coull": "The Board's clock is lying round the back of the harbour light, where it was thrown. I can't go and look at it. You could.",
		"buchan": "There's a clock lying out at the back of the light. I nearly broke my neck on it. Somebody ought to shift it."},
	"bottle_town": {
		"rennie": "There's a hole in the rock at the end of the strand, with boards over it. My grandfather said it was for fishing gear. He didn't say whose.",
		"baird": "The bairns dare each other to knock on the boards at the far end of the strand. One of them swears that something knocked back."},
	# the crossing
	"star_sea": {
		"main": "If you're ever out there in the fog, and you hear a bell, steer for it. I would. I'd want to know.",
		"duthie": "I've heard a bell these last two nights, out past the pier. There's no bell out there."},
	"carved_sea": {
		"geddes": "He carved a seal as well, my Italian. He put it in the water off the end of the wire. It might be anywhere by now."},
	"kept_sea": {
		"coull": "There's things in that channel I've steamed past and never gone back for. If you see something yellow, have the boathook ready."},
	"bottle_sea": {
		"rennie": "You get bottles in that channel. A Navy one came in, before my time, and my grandfather threw it back. He said it wasn't addressed to him."},
	# the rock
	"star_rock": {
		"main": "There's blue in the weed, round the back of the crag, down at the water. I saw it from the boat. I know that blue."},
	"carved_rock": {
		"geddes": "He sent a carving over to the keeper of this rock, the Christmas of 1942. I carried it across myself. It'll be up beside the light yet, if they'd any sense."},
	"kept_rock": {
		"coull": "There's an iron door in the back of that crag. Oil store, for the old lamp. Take a lantern in. Don't take a match."},
	"bottle_rock": {
		"rennie": "There's a glint in a crack by the path, under the ladder. I'm not going down for it. My knees are in the book as well."},
	# the holm
	"star_camp": {
		"duthie": "There's bits of a boat come ashore at the far end, outside the wire. I got as far as the gate. I didn't go on."},
	"carved_camp": {
		"buchan": "The floor in the quarters is wrong. Twenty-six years I've walked on ward floors. That one's got nothing under it.",
		"coull": "Walk across the quarters in your boots, and listen. Hear that? That's not a floor. That's a lid."},
	"kept_camp": {
		"baird": "Somebody's left a chess piece in the mess hut. It's made of bread. I said grace over it before I noticed."},
	"bottle_camp": {
		"buchan": "There's something up one of those towers that catches the sun. I don't do ladders. I do folk who've fallen off them."},
	# Gull Rock
	"star_gull": {
		"main": "The gulls have something bright over there, in among the nests. You can see it if the sun's low. They'll sit on anything."},
	"carved_gull": {
		"geddes": "They let six of them row over to Gull Rock for eggs, the once. The Italian came back without whatever it was he'd taken. He said it had the better view."},
	"kept_gull": {
		"baird": "There was a hermit on Gull Rock, twelve hundred years ago. It's in the parish history. Look for a low door. They liked you to come in with your head down."},
	"bottle_gull": {
		"rennie": "There's a Rennie in the oldest book who was put out on Gull Rock for the birds. He came home and never spoke of it. I've always wondered if he wrote it down."},
	# Hold the Town
	"star_hold": {
		"duthie": "Dougie used to come in off that pier smelling of smoke, and swear it was the engine. There's a loose stone in the wall out there. I never let on that I knew.",
		"main": "There's a stone in the pier wall that isn't mortared. Dougie showed me, the week before. I've never touched it."},
	"carved_hold": {
		"baird": "The bairns leave things on the flat stone behind the kirk. Buttons and shells. There's a hare there that's older than any of them."},
	"kept_hold": {
		"coull": "The laddie with the clipboard took down the old wick scissors, and left them lying out at the harbour light. I stepped over them. I've thought about that since.",
		"buchan": "Somebody's left scissors lying at the foot of the harbour light. Brass ones. If you'll not pick them up for me, do it for the next person in their bare feet."},
	"bottle_hold": {
		"duthie": "I boarded up the keg store at the back of The Creel. If you're fit to break it down you're welcome to it. There's a gun in there as well.",
		"coull": "There's a sign at the back of The Creel with my name on it. I never touched those kegs. Well, the once. Put your boathook through it for me.",
		"rennie": "Morag's boarded up the back of The Creel. I know what she paid for the nails, and it wasn't enough."},
}

## Somebody with a keeper on a job (they work a third faster with a pair of hands beside them).
const HELPING := {
	"baird": "I have it. Strike when you're ready.", "rennie": "Four nails. Make them count.", "coull": "Not there. There.",
	"duthie": "Mind your thumb.", "buchan": "Mind your thumb. I mean it.", "geddes": "You've done this before, I hope.", "main": "Got it.",
}
## On the rock none of them will cross the bridge before the last night.
const NO_FURTHER := "This is as far as I go. I'll wait here for you."

## "How do things stand?": what each of them knows, by what's true at the time (the place
## picks which: harbour.gd and StoryRock's talk_news).
const NEWS := {
	# Kirkhaven
	"doors": "The doors took it hard. A few boards on them before dark, if you can spare the time.",
	"bell": "The bell rope's parted. Splice it, and ring her once in the dark. Every lamp in the town burns white for it.",
	"kirk_sound": "The doors are sound and the bell's mended. I've had worse Wednesdays.",
	"diesel": "There's a can of diesel at the fuel berth by the pier every morning. It won't walk here.",
	"scrap": "There's scrap at my own door and by the fish shed. One bit of it mends a lamp.",
	"boards": "Driftwood's along the strand. It's boards for the kirk doors that you want it for.",
	"plenty": "We're not short of anything. Write that down. I never thought I'd say it.",
	"gen_dead": "She's wrecked. Get her mended before anything else: without her there's not a lamp in the town will light.",
	"gen_low": "She'll not see the night out on what's in her. Get some diesel in.",
	"lamps_out": "She's running sweet, and half the lamps aren't even switched in. Try the boxes along the quay.",
	"gen_good": "Fuel in her, lamps switched in. If anything goes wrong tonight it won't be my end of it.",
	"slips": "They'd sooner come up where it's dark. So put a lamp on at the head of every slip, and make them choose.",
	"slips_lit": "Every slip's lit. They'll go for the lamps, then. I would, if I hated anything that much.",
	"hurt": "One of you is walking wounded and pretending not to be. I'm not daft. Come here.",
	"well": "You're all in one piece. Let's keep it dull.",
	"clear": "It'll be clear tonight. Cold, and you'll see them coming.",
	"squall": "Squalls, by dark. The glass has been dropping since noon.",
	"storm": "It'll blow a gale tonight. Tie down anything you're fond of.",
	"horn": "When the horn goes I'll want somebody to walk with. I'm no good near the edge.",
	"light": "Stay where there's light. I know how that sounds. I mean it, though.",
	"rod": "There's a rod stood at the end of the pier. It's mine. Have it for an hour, if you've got an hour. They're biting.",
	# the rock
	"calm": "The sea's quiet. I'd like to say that's my doing.",
	"angry": "It's in a temper. You can hear it in the stones.",
	"bombs": "You've next to no petrol bombs, and I can count. The shed's where they're made.",
	"shells": "Cartridges, that's what we're short of. Look along the tideline: they come up in tins.",
	"arrows": "More arrows. You can't have too many. Well, you can, but we're nowhere near it.",
	"camp_low": "The camp's generator wants diesel. If she stops, those towers are only firewood.",
	"camp_hurt": "Half of what's round us is hanging off. Start with whatever's got a roof on it.",
	"camp_good": "The camp's in better shape than I am.",
	"hungry": "One of you's going hungry. There's no use in it. Eat, then be brave.",
	"no_food": "There's nothing in the store to cook. Potatoes in the beds, or eggs off Gull Rock. I'm not proud.",
	"fed": "Nobody's gone to bed hungry in this camp, and nobody's going to.",
	"nights": "%s, by my count. I've a very good count.",
	"rod_rock": "I've stood a rod out on your rock, on the edge by the garden. There's fish in under there, and we've to eat. It's quiet, too. You might want that.",
	"kraken": "It let go when the light came round. So that's what I'd do. Put the light in its eyes, and keep it there.",
	# Hold the Town
	"wave_kirk": "The doors will hold a while. They'd hold longer if somebody mended them between times.",
	"wave_build": "Put something in their road. They'll stop to break it, and that's when you hit them.",
	"wave_light": "Let the big light fill, then make it count. Sweep it along the front of them.",
	"wave_soup": "Get that down you. I've not time to argue and neither have you.",
	"wave_hurt": "You're bleeding on my shoes. Hold still.",
	"wave_kick": "Boot them off the edge of the quay. It's what I'd do. It's what I've always wanted to do.",
	"wave_near": "Stay near us when the horn goes. That's all. Just stay near.",
}
