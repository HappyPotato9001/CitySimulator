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
	local parent = ensureFolder()
	if #parent:GetChildren() >= 8 then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume * masterVolume
	sound.Parent = parent
	sound:Play()
	sound.Ended:Once(function()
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

local lastClick = -math.huge
function Feedback.select()
	local now = os.clock()
	if now - lastClick < 0.055 then
		return
	end
	lastClick = now
	playSound(Sounds.click, 0.12)
end

function Feedback.demolish()
	playSound(Sounds.bulldoze, 0.2)
end

function Feedback.upgrade()
	playSound(Sounds.place, 0.15)
end

function Feedback.railCouple()
	playSound(Sounds.railCouple, 0.22)
end

function Feedback.rankUp()
	playSound(Sounds.rankUp, 0.25)
end

function Feedback.milestone()
	playSound(Sounds.milestone, 0.2)
end

function Feedback.cashTick()
	playSound(Sounds.cashTick, 0.14)
end

function Feedback.contractComplete()
	playSound(Sounds.contractComplete, 0.22)
end

function Feedback.stationScore()
	playSound(Sounds.stationScore, 0.2)
end

function Feedback.trainHorn()
	playSound(Sounds.trainHorn, 0.26)
end

function Feedback.doorChime()
	playSound(Sounds.doorChime, 0.16)
end

function Feedback.policyToggle()
	playSound(Sounds.policyToggle, 0.14)
end

function Feedback.cameraSnap()
	playSound(Sounds.cameraSnap, 0.12)
end

function Feedback.trackSnap()
	playSound(Sounds.trackSnap, 0.12)
end

function Feedback.isMuted(): boolean
	return not enabled or masterVolume == 0
end

function Feedback.toggleMute(): boolean
	enabled = not enabled
	return Feedback.isMuted()
end

function Feedback.setVolume(value: number)
	if typeof(value) ~= "number" or value ~= value then
		return
	end
	masterVolume = math.clamp(value, 0, 1)
end

function Feedback.getVolume(): number
	return masterVolume
end

return Feedback
