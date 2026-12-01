--!strict
local SoundService = game:GetService("SoundService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sounds = require(ReplicatedStorage.Shared.FeedbackSounds)

local Feedback = {}
local masterVolume = 0.8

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

local function playSound(id: string, volume: number)
	if not enabled or id == "" or masterVolume == 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume * masterVolume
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
	playSound(Sounds.place, 0.18)
end

function Feedback.fail()
	playSound(Sounds.alert, 0.16)
end

function Feedback.select()
	playSound(Sounds.click, 0.12)
end

function Feedback.demolish()
	playSound(Sounds.bulldoze, 0.2)
end

function Feedback.upgrade()
	playSound(Sounds.place, 0.15)
end

function Feedback.milestone()
	playSound(Sounds.milestone, 0.2)
end

function Feedback.setVolume(value: number)
	masterVolume = math.clamp(value, 0, 1)
end

function Feedback.getVolume(): number
	return masterVolume
end

return Feedback
