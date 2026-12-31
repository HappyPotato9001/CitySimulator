local Rules = require("../src/shared/HappinessPopoverRules")

-- Mood tier mapping and edge clamping
local ecstatic = Rules.moodTier(92)
assert(ecstatic.label == "Ecstatic" and ecstatic.tone == "success" and ecstatic.score == 92, "Ecstatic tier")
local happy = Rules.moodTier(70)
assert(happy.label == "Happy" and happy.tone == "success", "Happy tier")
local content = Rules.moodTier(55)
assert(content.label == "Content" and content.tone == "accent", "Content tier")
local uneasy = Rules.moodTier(38)
assert(uneasy.label == "Uneasy" and uneasy.tone == "warning", "Uneasy tier")
local unhappy = Rules.moodTier(-10)
assert(unhappy.label == "Unhappy" and unhappy.tone == "danger" and unhappy.score == 0, "Unhappy clamp")
local nanMood = Rules.moodTier(0 / 0)
assert(nanMood.label == "Content" and nanMood.score == 55, "NaN fallback")

-- Factor partitioning, sorting, noise threshold, and cap
local breakdown = Rules.partitionFactors({
	{ label = "Parks & Plazas", delta = 6.5 },
	{ label = "High Taxes", delta = -8.2 },
	{ label = "Reliable Power", delta = 4.0 },
	{ label = "Traffic Congestion", delta = -3.5 },
	{ label = "Tiny Noise", delta = 0.1 },
	{ label = "Police Safety", delta = 2.0 },
}, 2)

assert(#breakdown.positives == 2, "Positives capped at 2")
assert(breakdown.positives[1].label == "Parks & Plazas" and breakdown.positives[1].formatted == "+6.5", "Positive sort")
assert(breakdown.positives[2].label == "Reliable Power", "Second positive sort")
assert(#breakdown.negatives == 2, "Two negative factors")
assert(breakdown.negatives[1].label == "High Taxes" and breakdown.negatives[1].formatted == "-8.2", "Negative sort")
assert(math.abs(breakdown.netDelta - 0.8) < 1e-6, "Net delta sums significant factors accurately")

-- Advisor tip targeting
local taxTip = Rules.advisorTip(50, breakdown.negatives, nil)
assert(string.find(string.lower(taxTip), "tax", 1, true) ~= nil, "Tax tip targeted: " .. taxTip)

local trafficTip = Rules.advisorTip(50, { { label = "Road Congestion", delta = -4.0, formatted = "-4.0" } }, nil)
assert(string.find(string.lower(trafficTip), "transit", 1, true) ~= nil, "Traffic tip mentions transit: " .. trafficTip)

local fallbackCustom = Rules.advisorTip(52, { { label = "Noise Spikes", delta = -2.0, formatted = "-2.0" } }, nil)
assert(string.find(fallbackCustom, "Noise Spikes", 1, true) ~= nil, "Unknown drag falls back cleanly")

local thrivingTip = Rules.advisorTip(82, {}, nil)
assert(string.find(thrivingTip, "thriving", 1, true) ~= nil, "High happiness tip")

local reasonTip = Rules.advisorTip(55, {}, { "Balanced neighborhood services" })
assert(reasonTip == "Balanced neighborhood services", "Reason fallback when no negative drag")

-- Newly covered factor labels return targeted tips instead of generic "Address '<label>'" fallback
for _, label in { "Environment", "Cleanliness", "Housing", "Service funding", "Abandonment", "Road access" } do
	local tip = Rules.advisorTip(40, { { label = label, delta = -5.0, formatted = "-5.0" } }, {})
	assert(
		string.find(tip, "Address '" .. label .. "'", 1, true) == nil,
		"Expected targeted tip for " .. label .. ": " .. tip
	)
end

print("HappinessPopoverRules: mood tiers, factor sorting, net delta, and advisor tip checks passed")
