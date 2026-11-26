--!strict
--[[
	Lightweight UI feedback (optional sounds). Fully playable muted.
	Uses only built-in SoundService programmatic beeps via Tone — kept silent
	by default; enable via Feedback.setEnabled(true).
]]

local SoundService = game:GetService("SoundService")

local Feedback = {}

local enabled = false -- default muted; player can enable in Help
local folder: Folder? = nil

local function ensureFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = SoundService:FindFirstChild("CityUISounds")
	if existing and existing:IsA("Folder") then
		folder = existing
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "CityUISounds"
	f.Parent = SoundService
	folder = f
	return f
end

local function playTone(playbackSpeed: number, volume: number)
	if not enabled then
		return
	end
	-- Built-in click asset (generic UI click); fails silently if unavailable.
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	sound.Volume = volume
	sound.PlaybackSpeed = playbackSpeed
	sound.Parent = ensureFolder()
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	task.delay(2, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

function Feedback.setEnabled(value: boolean)
	enabled = value
end

function Feedback.isEnabled(): boolean
	return enabled
end

function Feedback.success()
	playTone(1.15, 0.18)
end

function Feedback.fail()
	playTone(0.75, 0.16)
end

function Feedback.select()
	playTone(1.0, 0.12)
end

function Feedback.demolish()
	playTone(0.65, 0.2)
end

function Feedback.upgrade()
	playTone(1.35, 0.15)
end

return Feedback
