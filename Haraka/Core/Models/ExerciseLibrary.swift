import Foundation

/// Every exercise a coach can put in a program and a member can add to a workout, grouped by body
/// part. The ids of the original exercises are unchanged, so personal records and saved programs
/// still match.
enum ExerciseLibrary {
    /// The body parts, in the order the picker shows them.
    static let bodyParts = [
        "Chest", "Back", "Shoulders", "Biceps", "Triceps", "Legs", "Glutes", "Calves", "Core", "Full body",
    ]

    /// The whole library, by body part, then by name.
    static let all: [Exercise] = {
        let order = Dictionary(uniqueKeysWithValues: bodyParts.enumerated().map { ($1, $0) })
        return (originals + added).sorted {
            let left = order[$0.muscleGroup] ?? bodyParts.count, right = order[$1.muscleGroup] ?? bodyParts.count
            return left != right ? left < right : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }()

    /// The library in body-part sections, for pickers.
    static func sections(of exercises: [Exercise]) -> [(bodyPart: String, exercises: [Exercise])] {
        let grouped = Dictionary(grouping: exercises, by: \.muscleGroup)
        let known = bodyParts.compactMap { part in grouped[part].map { (part, $0) } }
        let other = grouped.keys.filter { !bodyParts.contains($0) }.sorted().compactMap { part in grouped[part].map { (part, $0) } }
        return (known + other).map { (bodyPart: $0.0, exercises: $0.1) }
    }

    /// The exercises the app shipped with first.
    private static let originals: [Exercise] = SampleWorkouts.exercises + [SampleCoaching.plank, SampleCoaching.kneePushUp]

    private static func exercise(_ id: String, _ name: String, _ group: String, _ cues: [String]) -> Exercise {
        Exercise(id: id, name: name, muscleGroup: group, formCues: cues)
    }

    private static let added: [Exercise] = [
        // MARK: Chest
        exercise("barbell-bench-press", "Barbell Bench Press", "Chest", [
            "Shoulder blades pulled back and down, feet flat on the floor.",
            "Lower the bar to your mid-chest with elbows about 45° from your body.",
            "Press up and slightly back until your arms are straight.",
        ]),
        exercise("incline-barbell-bench-press", "Incline Barbell Bench Press", "Chest", [
            "Set the bench to 30–45°.",
            "Lower the bar to your upper chest under control.",
            "Press up over your shoulders without bouncing.",
        ]),
        exercise("incline-dumbbell-press", "Incline Dumbbell Press", "Chest", [
            "Bench at 30–45°, dumbbells at chest height.",
            "Press up and slightly in until the dumbbells nearly touch.",
            "Lower slowly until you feel a stretch across your chest.",
        ]),
        exercise("decline-bench-press", "Decline Bench Press", "Chest", [
            "Hook your feet in and keep your shoulder blades pinned.",
            "Lower the bar to your lower chest.",
            "Press up in a straight line over your lower chest.",
        ]),
        exercise("dumbbell-fly", "Dumbbell Fly", "Chest", [
            "Slight bend in the elbows that stays the same all the way.",
            "Open your arms wide until you feel a stretch in your chest.",
            "Bring the dumbbells together as if hugging a tree.",
        ]),
        exercise("cable-crossover", "Cable Crossover", "Chest", [
            "Step forward with a slight lean and soft elbows.",
            "Bring the handles together in front of your chest.",
            "Return slowly until your hands are in line with your shoulders.",
        ]),
        exercise("machine-chest-press", "Machine Chest Press", "Chest", [
            "Set the seat so the handles are level with your mid-chest.",
            "Press forward without locking your elbows hard.",
            "Control the weight back until you feel a stretch.",
        ]),
        exercise("pec-deck", "Pec Deck Fly", "Chest", [
            "Sit tall with your back against the pad.",
            "Squeeze the handles together in front of you.",
            "Open slowly; stop before your shoulders roll forward.",
        ]),
        exercise("chest-dip", "Chest Dips", "Chest", [
            "Lean your body forward about 30°.",
            "Lower until your shoulders are just below your elbows.",
            "Press back up without shrugging.",
        ]),
        exercise("incline-push-up", "Incline Push-ups", "Chest", [
            "Hands on a bench or step, body in a straight line.",
            "Lower your chest to the edge.",
            "The higher the surface, the easier it is.",
        ]),
        exercise("decline-push-up", "Decline Push-ups", "Chest", [
            "Feet on a bench, hands on the floor a little wider than your shoulders.",
            "Keep your hips in line with your body.",
            "Lower your chest towards the floor, then press up.",
        ]),
        exercise("wide-push-up", "Wide Push-ups", "Chest", [
            "Hands wider than your shoulders, fingers forward.",
            "Lower your chest between your hands.",
            "Keep your body in one straight line.",
        ]),

        // MARK: Back
        exercise("barbell-deadlift", "Barbell Deadlift", "Back", [
            "Bar over the middle of your feet, shins close to it.",
            "Flat back, chest up, push the floor away.",
            "Stand tall at the top; lower the bar along your legs.",
        ]),
        exercise("pull-up", "Pull-ups", "Back", [
            "Hands a little wider than your shoulders, palms away.",
            "Pull your chest towards the bar, elbows down to your sides.",
            "Lower all the way to straight arms each time.",
        ]),
        exercise("chin-up", "Chin-ups", "Back", [
            "Palms facing you, hands shoulder-width apart.",
            "Pull until your chin is over the bar.",
            "Lower slowly to straight arms.",
        ]),
        exercise("barbell-row", "Barbell Bent-Over Row", "Back", [
            "Hinge forward to about 45° with a flat back.",
            "Pull the bar to your lower ribs.",
            "Lower under control without standing up.",
        ]),
        exercise("t-bar-row", "T-Bar Row", "Back", [
            "Chest up, knees soft, back flat.",
            "Pull the handle towards your chest, squeezing your shoulder blades.",
            "Let it down slowly to a full stretch.",
        ]),
        exercise("chest-supported-row", "Chest-Supported Dumbbell Row", "Back", [
            "Lie face down on an incline bench.",
            "Row the dumbbells up beside your ribs.",
            "Pause, then lower to straight arms.",
        ]),
        exercise("straight-arm-pulldown", "Straight-Arm Pulldown", "Back", [
            "Arms almost straight, slight forward lean.",
            "Pull the bar down to your thighs in an arc.",
            "Feel your lats work; don't bend your elbows more.",
        ]),
        exercise("inverted-row", "Inverted Row", "Back", [
            "Hang under a bar or rings with your body straight.",
            "Pull your chest to the bar.",
            "Lower with control; bend your knees to make it easier.",
        ]),
        exercise("back-extension", "Back Extension", "Back", [
            "Hips on the pad, body in a straight line.",
            "Lower your chest by hinging at the hips.",
            "Rise until your body is straight again; don't over-arch.",
        ]),
        exercise("rack-pull", "Rack Pull", "Back", [
            "Bar set just below your knees in a rack.",
            "Flat back, then drive your hips forward to stand.",
            "Squeeze your upper back at the top.",
        ]),
        exercise("superman", "Superman Hold", "Back", [
            "Lie face down with your arms overhead.",
            "Lift your arms, chest and legs a little off the floor.",
            "Hold, keeping your neck in line with your spine.",
        ]),
        exercise("close-grip-pulldown", "Close-Grip Lat Pulldown", "Back", [
            "Use a V-handle and sit tall.",
            "Pull the handle to your upper chest, elbows close.",
            "Let your arms straighten fully at the top.",
        ]),

        // MARK: Shoulders
        exercise("dumbbell-shoulder-press", "Seated Dumbbell Shoulder Press", "Shoulders", [
            "Back against the bench, dumbbells at ear height.",
            "Press up until your arms are straight.",
            "Lower slowly to ear height.",
        ]),
        exercise("arnold-press", "Arnold Press", "Shoulders", [
            "Start with palms facing you at chin height.",
            "Rotate your palms forward as you press up.",
            "Reverse the turn on the way down.",
        ]),
        exercise("lateral-raise", "Dumbbell Lateral Raise", "Shoulders", [
            "Slight bend in the elbows, light weights.",
            "Raise your arms out to the side to shoulder height.",
            "Lower slowly; don't swing.",
        ]),
        exercise("cable-lateral-raise", "Cable Lateral Raise", "Shoulders", [
            "Stand side-on to the cable, handle in the far hand.",
            "Raise your arm out to shoulder height.",
            "Control it back down across your body.",
        ]),
        exercise("front-raise", "Dumbbell Front Raise", "Shoulders", [
            "Stand tall, dumbbells in front of your thighs.",
            "Raise one or both arms forward to shoulder height.",
            "Lower slowly without leaning back.",
        ]),
        exercise("rear-delt-fly", "Rear Delt Fly", "Shoulders", [
            "Hinge forward with a flat back.",
            "Raise the dumbbells out to the side, elbows soft.",
            "Squeeze the backs of your shoulders, then lower.",
        ]),
        exercise("face-pull", "Face Pull", "Shoulders", [
            "Rope at upper-chest height, thumbs towards you.",
            "Pull the rope towards your face, hands apart.",
            "Finish with your elbows high and shoulders back.",
        ]),
        exercise("upright-row", "Upright Row", "Shoulders", [
            "Hands about shoulder-width on the bar.",
            "Pull up to chest height, elbows leading.",
            "Stop if it pinches your shoulders.",
        ]),
        exercise("machine-shoulder-press", "Machine Shoulder Press", "Shoulders", [
            "Handles level with your shoulders.",
            "Press up without arching your lower back.",
            "Lower until your hands are at shoulder height.",
        ]),
        exercise("pike-push-up", "Pike Push-ups", "Shoulders", [
            "Hips high, body in an upside-down V.",
            "Lower your head towards the floor between your hands.",
            "Press back up through your shoulders.",
        ]),
        exercise("reverse-pec-deck", "Reverse Pec Deck", "Shoulders", [
            "Face the pad, arms straight in front.",
            "Open your arms out wide.",
            "Squeeze the backs of your shoulders, then return slowly.",
        ]),

        // MARK: Biceps
        exercise("barbell-curl", "Barbell Curl", "Biceps", [
            "Elbows pinned to your sides.",
            "Curl the bar up to your shoulders.",
            "Lower all the way without swinging.",
        ]),
        exercise("ez-bar-curl", "EZ-Bar Curl", "Biceps", [
            "Hold the angled grips, elbows at your sides.",
            "Curl up and squeeze at the top.",
            "Lower slowly to straight arms.",
        ]),
        exercise("hammer-curl", "Hammer Curl", "Biceps", [
            "Palms facing each other the whole time.",
            "Curl up without moving your elbows forward.",
            "Lower under control.",
        ]),
        exercise("incline-dumbbell-curl", "Incline Dumbbell Curl", "Biceps", [
            "Lie back on a 45° bench, arms hanging straight.",
            "Curl up while your upper arms stay still.",
            "Lower until your arms are fully straight.",
        ]),
        exercise("preacher-curl", "Preacher Curl", "Biceps", [
            "Upper arms flat on the pad.",
            "Curl up until your forearms are upright.",
            "Lower slowly; don't let the weight drop.",
        ]),
        exercise("concentration-curl", "Concentration Curl", "Biceps", [
            "Sit, elbow resting against your inner thigh.",
            "Curl the dumbbell towards your shoulder.",
            "Lower slowly to a full stretch.",
        ]),
        exercise("cable-curl", "Cable Curl", "Biceps", [
            "Stand close to the pulley, elbows at your sides.",
            "Curl the bar up to your chest.",
            "Keep tension on the way down.",
        ]),
        exercise("spider-curl", "Spider Curl", "Biceps", [
            "Lie chest-down on an incline bench, arms hanging.",
            "Curl up and squeeze hard at the top.",
            "Lower to straight arms.",
        ]),
        exercise("reverse-curl", "Reverse Barbell Curl", "Biceps", [
            "Palms facing down, elbows at your sides.",
            "Curl the bar up to your shoulders.",
            "Lower slowly; this also works your forearms.",
        ]),
        exercise("zottman-curl", "Zottman Curl", "Biceps", [
            "Curl up with palms facing up.",
            "Turn your palms down at the top.",
            "Lower slowly with palms down, then turn back.",
        ]),
        exercise("resistance-band-curl", "Resistance Band Curl", "Biceps", [
            "Stand on the band, handles at your sides.",
            "Curl up, keeping your elbows still.",
            "Lower against the band's pull.",
        ]),
        exercise("chin-up-negative", "Chin-up Negatives", "Biceps", [
            "Jump or step up to the top of a chin-up.",
            "Lower yourself as slowly as you can, 3–5 seconds.",
            "Reset and repeat.",
        ]),

        // MARK: Triceps
        exercise("tricep-pushdown", "Triceps Rope Pushdown", "Triceps", [
            "Elbows tucked at your sides.",
            "Push the rope down and spread it at the bottom.",
            "Return until your forearms are just above parallel.",
        ]),
        exercise("straight-bar-pushdown", "Straight-Bar Pushdown", "Triceps", [
            "Hands shoulder-width on the bar.",
            "Push down until your arms are straight.",
            "Keep your elbows still.",
        ]),
        exercise("overhead-tricep-extension", "Overhead Dumbbell Triceps Extension", "Triceps", [
            "Hold one dumbbell overhead with both hands.",
            "Lower it behind your head, elbows pointing up.",
            "Straighten your arms back up.",
        ]),
        exercise("skull-crusher", "Skull Crusher", "Triceps", [
            "Lie on a bench, bar over your forehead.",
            "Bend only at the elbows to lower it.",
            "Straighten your arms without flaring your elbows.",
        ]),
        exercise("close-grip-bench-press", "Close-Grip Bench Press", "Triceps", [
            "Hands about shoulder-width apart.",
            "Lower the bar to your lower chest, elbows close.",
            "Press up by straightening your arms.",
        ]),
        exercise("bench-dip", "Bench Dips", "Triceps", [
            "Hands on the edge of a bench behind you.",
            "Lower until your elbows are at about 90°.",
            "Push back up; bend your knees to make it easier.",
        ]),
        exercise("tricep-dip", "Parallel Bar Dips", "Triceps", [
            "Body upright, elbows close to your sides.",
            "Lower until your upper arms are parallel to the floor.",
            "Press up to straight arms.",
        ]),
        exercise("tricep-kickback", "Dumbbell Kickback", "Triceps", [
            "Hinge forward, upper arm level with your body.",
            "Straighten your arm behind you.",
            "Lower only your forearm back down.",
        ]),
        exercise("diamond-push-up", "Diamond Push-ups", "Triceps", [
            "Hands together under your chest in a diamond shape.",
            "Lower with elbows close to your body.",
            "Press up; use your knees to make it easier.",
        ]),
        exercise("cable-overhead-extension", "Cable Overhead Triceps Extension", "Triceps", [
            "Face away from the cable, rope behind your head.",
            "Straighten your arms forward and up.",
            "Return slowly to a deep stretch.",
        ]),
        exercise("jm-press", "JM Press", "Triceps", [
            "Close grip, lower the bar towards your upper chest and chin.",
            "Let your elbows travel forward slightly.",
            "Press back up by straightening your arms.",
        ]),
        exercise("single-arm-pushdown", "Single-Arm Cable Pushdown", "Triceps", [
            "One handle, elbow pinned at your side.",
            "Push down to a straight arm.",
            "Return slowly; do both arms.",
        ]),

        // MARK: Legs
        exercise("barbell-back-squat", "Barbell Back Squat", "Legs", [
            "Bar on your upper back, feet shoulder-width.",
            "Sit down between your heels, knees following your toes.",
            "Drive up through your whole foot.",
        ]),
        exercise("front-squat", "Front Squat", "Legs", [
            "Bar on the front of your shoulders, elbows high.",
            "Squat down keeping your chest up.",
            "Stand up without letting your elbows drop.",
        ]),
        exercise("leg-press", "Leg Press", "Legs", [
            "Feet shoulder-width in the middle of the plate.",
            "Lower until your knees are at about 90°.",
            "Press up without locking your knees.",
        ]),
        exercise("bulgarian-split-squat", "Bulgarian Split Squat", "Legs", [
            "Back foot on a bench, front foot well forward.",
            "Lower your back knee towards the floor.",
            "Push up through your front heel.",
        ]),
        exercise("walking-lunge", "Walking Lunges", "Legs", [
            "Long step forward, torso upright.",
            "Lower until both knees are at about 90°.",
            "Step through into the next lunge.",
        ]),
        exercise("reverse-lunge", "Reverse Lunges", "Legs", [
            "Step back and lower your back knee.",
            "Keep your front knee over your ankle.",
            "Push through your front foot to stand.",
        ]),
        exercise("leg-extension", "Leg Extension", "Legs", [
            "Knees in line with the machine's pivot.",
            "Straighten your legs and squeeze your thighs.",
            "Lower slowly.",
        ]),
        exercise("lying-leg-curl", "Lying Leg Curl", "Legs", [
            "Pad just above your heels, hips pressed down.",
            "Curl your heels towards your glutes.",
            "Lower under control.",
        ]),
        exercise("seated-leg-curl", "Seated Leg Curl", "Legs", [
            "Thigh pad snug, back against the seat.",
            "Pull the pad down and back.",
            "Return slowly to straight legs.",
        ]),
        exercise("hack-squat", "Hack Squat", "Legs", [
            "Back flat against the pad, feet shoulder-width.",
            "Lower until your thighs are about parallel.",
            "Push up through your whole foot.",
        ]),
        exercise("step-up", "Dumbbell Step-ups", "Legs", [
            "Whole foot on a knee-height box.",
            "Push through that foot to stand on the box.",
            "Step down slowly and switch legs.",
        ]),
        exercise("bodyweight-squat", "Bodyweight Squats", "Legs", [
            "Feet shoulder-width, arms forward for balance.",
            "Sit back and down as low as is comfortable.",
            "Stand up tall, squeezing your glutes.",
        ]),
        exercise("wall-sit", "Wall Sit", "Legs", [
            "Back flat against a wall.",
            "Slide down until your knees are at 90°.",
            "Hold, breathing steadily.",
        ]),
        exercise("nordic-curl", "Nordic Hamstring Curl", "Legs", [
            "Kneel with your heels anchored.",
            "Lower your body forward as slowly as you can.",
            "Catch yourself with your hands, then push back up.",
        ]),
        exercise("sumo-squat", "Dumbbell Sumo Squat", "Legs", [
            "Wide stance, toes turned out, dumbbell between your legs.",
            "Squat down keeping your chest tall.",
            "Push your knees out as you stand.",
        ]),

        // MARK: Glutes
        exercise("barbell-hip-thrust", "Barbell Hip Thrust", "Glutes", [
            "Upper back on a bench, bar over your hips.",
            "Drive your hips up until your body is level.",
            "Squeeze your glutes at the top, chin tucked.",
        ]),
        exercise("glute-bridge", "Glute Bridge", "Glutes", [
            "Lie on your back, knees bent, feet flat.",
            "Push through your heels to lift your hips.",
            "Squeeze at the top, then lower slowly.",
        ]),
        exercise("single-leg-glute-bridge", "Single-Leg Glute Bridge", "Glutes", [
            "One foot flat, the other leg straight.",
            "Lift your hips level using one leg.",
            "Keep your hips square; switch sides.",
        ]),
        exercise("cable-kickback", "Cable Glute Kickback", "Glutes", [
            "Ankle strap on, hold the machine for balance.",
            "Kick your leg straight back.",
            "Squeeze your glute without arching your back.",
        ]),
        exercise("sumo-deadlift", "Sumo Deadlift", "Glutes", [
            "Wide stance, hands inside your knees.",
            "Chest up, push your knees out.",
            "Stand by driving your hips forward.",
        ]),
        exercise("good-morning", "Good Morning", "Glutes", [
            "Bar on your upper back, knees soft.",
            "Hinge forward with a flat back.",
            "Return by driving your hips forward.",
        ]),
        exercise("hip-abduction-machine", "Hip Abduction Machine", "Glutes", [
            "Sit tall, pads on the outside of your knees.",
            "Push your knees apart.",
            "Return slowly.",
        ]),
        exercise("donkey-kick", "Donkey Kicks", "Glutes", [
            "On hands and knees, back flat.",
            "Kick one heel up towards the ceiling, knee bent.",
            "Lower without touching down; switch sides.",
        ]),
        exercise("fire-hydrant", "Fire Hydrants", "Glutes", [
            "On hands and knees.",
            "Lift one bent knee out to the side.",
            "Keep your hips level; switch sides.",
        ]),
        exercise("frog-pump", "Frog Pumps", "Glutes", [
            "Lie on your back, soles of your feet together.",
            "Lift your hips with short, quick reps.",
            "Squeeze at the top of each rep.",
        ]),
        exercise("banded-lateral-walk", "Banded Lateral Walk", "Glutes", [
            "Band above your knees, half-squat.",
            "Step sideways, keeping tension on the band.",
            "Don't let your knees cave in.",
        ]),
        exercise("curtsy-lunge", "Curtsy Lunge", "Glutes", [
            "Step one foot back and across behind the other.",
            "Lower until your front thigh is about parallel.",
            "Push back to the start; switch sides.",
        ]),

        // MARK: Calves
        exercise("standing-calf-raise", "Standing Calf Raise", "Calves", [
            "Balls of your feet on a step.",
            "Rise as high as you can.",
            "Lower your heels below the step for a stretch.",
        ]),
        exercise("seated-calf-raise", "Seated Calf Raise", "Calves", [
            "Knees under the pad, balls of your feet on the edge.",
            "Push up onto your toes.",
            "Lower slowly to a full stretch.",
        ]),
        exercise("single-leg-calf-raise", "Single-Leg Calf Raise", "Calves", [
            "Stand on one foot on a step, hold on for balance.",
            "Rise up onto your toes.",
            "Lower slowly; switch legs.",
        ]),
        exercise("leg-press-calf-raise", "Leg Press Calf Raise", "Calves", [
            "Balls of your feet at the bottom of the plate, legs straight.",
            "Push the plate away with your toes.",
            "Let it back until you feel a stretch.",
        ]),
        exercise("donkey-calf-raise", "Donkey Calf Raise", "Calves", [
            "Hinge forward, hands on a support.",
            "Rise up onto your toes.",
            "Lower your heels below the step.",
        ]),
        exercise("jump-rope", "Jump Rope", "Calves", [
            "Stay on the balls of your feet.",
            "Small, quick jumps; turn the rope with your wrists.",
            "Keep your knees soft.",
        ]),

        // MARK: Core
        exercise("crunch", "Crunches", "Core", [
            "Lie on your back, knees bent.",
            "Curl your shoulders off the floor.",
            "Lower slowly; don't pull on your neck.",
        ]),
        exercise("bicycle-crunch", "Bicycle Crunches", "Core", [
            "Hands by your head, legs raised.",
            "Bring one elbow towards the opposite knee.",
            "Switch sides in a steady rhythm.",
        ]),
        exercise("hanging-leg-raise", "Hanging Leg Raise", "Core", [
            "Hang from a bar without swinging.",
            "Raise your legs to hip height or higher.",
            "Lower slowly.",
        ]),
        exercise("lying-leg-raise", "Lying Leg Raise", "Core", [
            "Lie flat, hands under your hips.",
            "Raise your straight legs to vertical.",
            "Lower without letting your back arch.",
        ]),
        exercise("russian-twist", "Russian Twist", "Core", [
            "Sit leaning back, feet up or on the floor.",
            "Turn your shoulders from side to side.",
            "Hold a weight to make it harder.",
        ]),
        exercise("side-plank", "Side Plank", "Core", [
            "Elbow under your shoulder, body in a straight line.",
            "Lift your hips off the floor.",
            "Hold, then switch sides.",
        ]),
        exercise("dead-bug", "Dead Bug", "Core", [
            "Lie on your back, arms up, knees bent at 90°.",
            "Lower the opposite arm and leg towards the floor.",
            "Keep your lower back pressed down; switch sides.",
        ]),
        exercise("bird-dog", "Bird Dog", "Core", [
            "On hands and knees, back flat.",
            "Reach one arm forward and the opposite leg back.",
            "Hold, return, and switch sides.",
        ]),
        exercise("ab-wheel-rollout", "Ab Wheel Rollout", "Core", [
            "Kneel holding the wheel under your shoulders.",
            "Roll forward as far as you can with a flat back.",
            "Pull back using your abs.",
        ]),
        exercise("cable-crunch", "Cable Crunch", "Core", [
            "Kneel facing the cable, rope by your head.",
            "Crunch down, bringing your elbows to your thighs.",
            "Return slowly.",
        ]),
        exercise("pallof-press", "Pallof Press", "Core", [
            "Stand side-on to a cable at chest height.",
            "Press the handle straight out and hold.",
            "Don't let the cable turn your body.",
        ]),
        exercise("hollow-hold", "Hollow Body Hold", "Core", [
            "Lie on your back, arms overhead.",
            "Lift your shoulders and legs a little off the floor.",
            "Press your lower back down and hold.",
        ]),
        exercise("v-up", "V-ups", "Core", [
            "Lie flat, arms overhead.",
            "Lift your arms and legs to meet over your hips.",
            "Lower slowly to the start.",
        ]),
        exercise("flutter-kick", "Flutter Kicks", "Core", [
            "Lie on your back, legs a little off the floor.",
            "Kick your legs up and down in small movements.",
            "Keep your lower back pressed down.",
        ]),

        // MARK: Full body
        exercise("kettlebell-swing", "Kettlebell Swing", "Full body", [
            "Hinge at the hips, kettlebell between your legs.",
            "Snap your hips forward to swing it to chest height.",
            "Let it fall back and hinge again.",
        ]),
        exercise("thruster", "Dumbbell Thruster", "Full body", [
            "Dumbbells at your shoulders, squat down.",
            "Stand up and press the dumbbells overhead in one move.",
            "Bring them back to your shoulders as you squat.",
        ]),
        exercise("clean-and-press", "Dumbbell Clean and Press", "Full body", [
            "Start with the dumbbells by your shins.",
            "Pull them to your shoulders, then press overhead.",
            "Lower in two steps back to the floor.",
        ]),
        exercise("farmers-walk", "Farmer's Walk", "Full body", [
            "Heavy dumbbells at your sides, stand tall.",
            "Walk with short, quick steps.",
            "Keep your shoulders back and core braced.",
        ]),
        exercise("bear-crawl", "Bear Crawl", "Full body", [
            "Hands and feet on the floor, knees just above it.",
            "Move the opposite hand and foot together.",
            "Keep your back flat and hips low.",
        ]),
        exercise("jumping-jack", "Jumping Jacks", "Full body", [
            "Jump your feet out as your arms go overhead.",
            "Jump back to the start.",
            "Land softly on the balls of your feet.",
        ]),
        exercise("high-knees", "High Knees", "Full body", [
            "Run on the spot.",
            "Bring your knees up to hip height.",
            "Pump your arms and stay light on your feet.",
        ]),
        exercise("box-jump", "Box Jumps", "Full body", [
            "Stand facing a sturdy box.",
            "Swing your arms and jump onto it, landing softly.",
            "Step down, don't jump down.",
        ]),
        exercise("turkish-get-up", "Turkish Get-up", "Full body", [
            "Lie down holding a kettlebell straight up.",
            "Rise to standing in steps, eyes on the weight.",
            "Reverse the steps back to the floor.",
        ]),
        exercise("battle-ropes", "Battle Rope Waves", "Full body", [
            "Half-squat, a rope end in each hand.",
            "Make fast waves by moving your arms up and down.",
            "Keep your core braced.",
        ]),
        exercise("rowing-machine", "Rowing Machine", "Full body", [
            "Push with your legs first, then lean back, then pull.",
            "Return in reverse: arms, body, legs.",
            "Keep a steady stroke rate.",
        ]),
        exercise("medicine-ball-slam", "Medicine Ball Slam", "Full body", [
            "Lift the ball overhead, rising onto your toes.",
            "Slam it into the floor as hard as you can.",
            "Squat to pick it up and repeat.",
        ]),
    ]
}
