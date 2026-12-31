--!strict

const ChangeHistoryService = game:GetService("ChangeHistoryService")
const CollectionService = game:GetService("CollectionService")
const ReplicatedStorage = game:GetService("ReplicatedStorage")
const RunService = game:GetService("RunService")
const Selection = game:GetService("Selection")

const Prisma = require(script.Prisma)
const Binder = require(script.Prisma.Utility.Binder)

-- Register collision group

if RunService:IsServer() then
	workspace:RegisterCollisionGroup("PrismaParticle")
	workspace:RegisterCollisionGroup("StudioSelectable")
	
	if workspace:IsCollisionGroupRegistered("PrismaParticle") and workspace:IsCollisionGroupRegistered("StudioSelectable") then
		workspace:CollisionGroupSetCollidable("PrismaParticle", "StudioSelectable", false)
	else
		warn("[PrismaPlugin]: Unable to register collision group for particles! They may interfere with studio viewport selections.")
	end
end

-- Main Menu & Toolbar

local pluginMenu = plugin:CreatePluginMenu("Menu")
pluginMenu.Name = "Menu"

local toolbar = plugin:CreateToolbar("Prisma")
local button = toolbar:CreateButton("Prisma", "Insert & preview emitters", "rbxassetid://131867498991379", "Prisma")

button.Click:Connect(function()
	pluginMenu:ShowAsync()
end)

-- Insert Emitter

local function InsertEmitter(fullAttributes: boolean?)
	local tag = if fullAttributes then "Full" else "Basic"
	local recording = ChangeHistoryService:TryBeginRecording(`Insert Emitter - {tag}`)
	
	if RunService:IsEdit() and not recording then return end
	
	local instances = {}
	
	for _, selection in Selection:Get() do
		local instance = Prisma.newInstance(fullAttributes)
		instance.Parent = selection
		table.insert(instances, instance)
	end
	
	if #instances == 0 then
		local instance = Prisma.newInstance(fullAttributes)
		instance.Parent = workspace
		table.insert(instances, instance)
	end
	
	Selection:Set(instances)
	
	if recording then
		ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	end
end

local emitterMenu = plugin:CreatePluginMenu("EmitterMenu", "New Emitter", "rbxassetid://131867498991379")
emitterMenu.Name = "New Emitter"

local basicInsertAction = emitterMenu:AddNewAction("InsertBasicEmitter", "Basic") :: PluginAction
basicInsertAction.Name = "InsertBasicEmitter"

basicInsertAction.Triggered:Connect(function()
	InsertEmitter(false)
end)

local fullInsertAction = emitterMenu:AddNewAction("InsertFullEmitter", "All Attributes") :: PluginAction
fullInsertAction.Name = "InsertFullEmitter"

fullInsertAction.Triggered:Connect(function()
	InsertEmitter(true)
end)

pluginMenu:AddMenu(emitterMenu)

-- Skip all other menus during live tests

if not RunService:IsEdit() then return end

-- Preview Options

const PREVIEW_TYPES = {
	{ActionId = "PreviewAll", Text = "All"},
	{ActionId = "PreviewSelected", Text = "Selected"},
	{ActionId = "PreviewNone", Text = "None"},
}

local previewMenu = plugin:CreatePluginMenu("PreviewMenu", "Preview")
previewMenu.Name = "Preview"

local actions = {} :: {[string]: PluginAction}
local boundInstances = {} :: {[Instance]: boolean}

local function UpdatePreview(option: string)
	-- Destroy and remake the entire menu just because you can't modify action icons!!!
	
	for _, action in actions do
		action:Destroy()
	end
	
	previewMenu:Clear()
	
	for _, previewType in PREVIEW_TYPES do
		local actionId, text = previewType.ActionId, previewType.Text
		local icon = if text == option then "rbxasset://studio_svg_textures/Lua/Tutorials/Dark/Standard/Checkmark@2x.png" else nil
		
		local previewAction = previewMenu:AddNewAction(`{actionId} {tostring(os.clock())}`, text, icon) :: PluginAction
		previewAction.Name = text
		
		previewAction.Triggered:Connect(function()
			UpdatePreview(text)
		end)
		
		actions[actionId] = previewAction
	end
	
	if option == "All" then
		for _, instance in CollectionService:GetTagged(Binder.EMITTER_TAG) do
			Binder.BindInstance(instance)
			boundInstances[instance] = true
		end
	elseif option == "Selected" then
		local newBinds = {}
		
		for _, selected in Selection:Get() do
			if selected:HasTag("PrismaEmitter") then
				Binder.BindInstance(selected)
				boundInstances[selected] = true
				newBinds[selected] = true
			end 
			
			for _, instance in selected:QueryDescendants(`.{Binder.EMITTER_TAG}`) do
				Binder.BindInstance(instance)
				boundInstances[instance] = true
				newBinds[instance] = true
			end
		end
		
		for instance in boundInstances do
			if not newBinds[instance] then
				Binder.UnbindInstance(instance)
				boundInstances[instance] = nil
			end
		end
	elseif option == "None" then
		for instance in boundInstances do
			Binder.UnbindInstance(instance)
		end
		
		table.clear(boundInstances)
	end
	
	plugin:SetSetting("PreviewType", option)
end

Selection.SelectionChanged:Connect(function()
	if plugin:GetSetting("PreviewType") == "Selected" then
		UpdatePreview("Selected")
	end
end)

pluginMenu:AddMenu(previewMenu)

-- Insert Prisma Module

pluginMenu:AddSeparator()

local insertModuleAction = pluginMenu:AddNewAction("InsertModule", "Insert Module",
	"rbxasset://studio_svg_textures/Shared/InsertableObjects/Dark/Standard/ModuleScript@2x.png") :: PluginAction
insertModuleAction.Name = "Insert Module"

insertModuleAction.Triggered:Connect(function()
	local recording = ChangeHistoryService:TryBeginRecording("Insert Module")
	
	if not recording then return end
	
	local module = script.Prisma:Clone()
	module.Parent = ReplicatedStorage
	
	Selection:Set({module})
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
	print("[PrismaPlugin]: Inserted the latest Prisma version into ReplicatedStorage. Require the module from a LocalScript to activate particles at runtime.")
end)

-- Initialize

UpdatePreview(plugin:GetSetting("PreviewType") or "Selected")
Prisma:SetAutoUpdateEnabled(true)

local autoUpdate = task.spawn(function()
	while true do
		local step = task.wait()
		
		Prisma:Update(step)
	end
end)

plugin.Unloading:Connect(function()
	task.cancel(autoUpdate)
	
	for emitter in Prisma:IterEmitters() do
		emitter:Destroy()
	end
	
	for particle in Prisma:IterParticles() do
		particle:Destroy()
	end
	
	workspace:UnregisterCollisionGroup("PrismaParticle")
end)
