--!strict
-- SpriteRenderer.luau
-- EmbeddedSheets(EditableImage) 및 업로드된 rbxassetid 시트를 Pixelated ImageLabel로 렌더링합니다.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SpriteManifest = require(Shared:WaitForChild("SpriteManifest"))
local EmbeddedSheets = require(Shared:WaitForChild("EmbeddedSheets"))

local SpriteRenderer = {}

export type SpriteHandle = {
	root: ImageLabel,
	currentSheet: string,
	currentKey: string,
	facing: number,
	visible: boolean,
}

local runtimeSheetContents: { [string]: Content } = {}
local runtimeSheetTried: { [string]: boolean } = {}
local warnedEditableImage = false

local function getRuntimeSheetContent(sheetName: string): Content?
	if runtimeSheetContents[sheetName] then
		return runtimeSheetContents[sheetName]
	end
	if runtimeSheetTried[sheetName] then
		return nil
	end
	runtimeSheetTried[sheetName] = true

	local pixelBuf, width, height = EmbeddedSheets.decodeRGBA(sheetName)
	if not pixelBuf or width <= 0 or height <= 0 then
		return nil
	end

	local ok, contentOrErr = pcall(function()
		local editable = AssetService:CreateEditableImage({
			Size = Vector2.new(width, height),
		})
		editable:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), pixelBuf)
		return Content.fromObject(editable)
	end)

	if ok and contentOrErr then
		runtimeSheetContents[sheetName] = contentOrErr
		return contentOrErr
	else
		if not warnedEditableImage then
			warnedEditableImage = true
			warn(
				"[DungeonFX2D] EditableImage 로드 안내: 배포된 게임에서는 Game Settings -> Security -> Allow Mesh / Image APIs를 켜거나, assets/spritesheets/*.png를 업로드해 SpriteManifest.Sheets에 rbxassetid를 넣어주세요. 상세:",
				contentOrErr
			)
		end
		return nil
	end
end

local function applySheet(image: ImageLabel, sheetName: string)
	if SpriteManifest.hasUploadedSheet(sheetName) then
		image.Image = SpriteManifest.Sheets[sheetName]
	else
		local runtimeContent = getRuntimeSheetContent(sheetName)
		if runtimeContent then
			(image :: any).ImageContent = runtimeContent
		end
	end
end

function SpriteRenderer.createRawSprite(parent: GuiObject, zIndex: number?, name: string?): SpriteHandle
	local image = Instance.new("ImageLabel")
	image.Name = name or "Sprite"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.ScaleType = Enum.ScaleType.Stretch
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.ZIndex = zIndex or 1
	image.Parent = parent

	return {
		root = image,
		currentSheet = "",
		currentKey = "",
		facing = 1,
		visible = true,
	}
end

function SpriteRenderer.createSprite(parent: GuiObject, initialKey: string, zIndex: number?): SpriteHandle
	local handle = SpriteRenderer.createRawSprite(parent, zIndex, initialKey)
	SpriteRenderer.setSprite(handle, initialKey, 1)
	return handle
end

function SpriteRenderer.setSheetFrame(handle: SpriteHandle, sheetName: string, x: number, y: number, w: number, h: number, facing: number?)
	local dir = if facing == -1 then -1 else 1
	if handle.currentSheet ~= sheetName then
		handle.currentSheet = sheetName
		applySheet(handle.root, sheetName)
	end
	handle.facing = dir
	if dir == -1 then
		handle.root.ImageRectOffset = Vector2.new(x + w, y)
		handle.root.ImageRectSize = Vector2.new(-w, h)
	else
		handle.root.ImageRectOffset = Vector2.new(x, y)
		handle.root.ImageRectSize = Vector2.new(w, h)
	end
end

function SpriteRenderer.setSprite(handle: SpriteHandle, spriteKey: string, facing: number?)
	local dir = if facing == -1 then -1 else 1
	if handle.currentKey == spriteKey and handle.facing == dir then
		return
	end

	local entry = SpriteManifest.Sprites[spriteKey]
	if not entry then
		warn("[SpriteRenderer] Unknown sprite key:", spriteKey)
		return
	end

	handle.currentKey = spriteKey
	SpriteRenderer.setSheetFrame(handle, entry.sheet, entry.x, entry.y, entry.w, entry.h, dir)
end

function SpriteRenderer.setVirtualRect(handle: SpriteHandle, px: number, py: number, w: number, h: number)
	handle.root.AnchorPoint = Vector2.zero
	handle.root.Position = UDim2.fromScale(math.round(px) / Config.VIRTUAL_WIDTH, math.round(py) / Config.VIRTUAL_HEIGHT)
	handle.root.Size = UDim2.fromScale(w / Config.VIRTUAL_WIDTH, h / Config.VIRTUAL_HEIGHT)
end

function SpriteRenderer.setVirtualPivot(handle: SpriteHandle, px: number, py: number, w: number, h: number, pivotX: number, pivotY: number)
	handle.root.AnchorPoint = Vector2.new(pivotX, pivotY)
	handle.root.Position = UDim2.fromScale(math.round(px) / Config.VIRTUAL_WIDTH, math.round(py) / Config.VIRTUAL_HEIGHT)
	handle.root.Size = UDim2.fromScale(w / Config.VIRTUAL_WIDTH, h / Config.VIRTUAL_HEIGHT)
end

function SpriteRenderer.setScaleRect(handle: SpriteHandle, sx: number, sy: number, sw: number, sh: number)
	handle.root.AnchorPoint = Vector2.zero
	handle.root.Position = UDim2.fromScale(sx, sy)
	handle.root.Size = UDim2.fromScale(sw, sh)
end

function SpriteRenderer.setTint(handle: SpriteHandle, color: Color3)
	handle.root.ImageColor3 = color
end

function SpriteRenderer.setRotation(handle: SpriteHandle, deg: number)
	handle.root.Rotation = deg
end

function SpriteRenderer.setZIndex(handle: SpriteHandle, z: number)
	handle.root.ZIndex = z
end

function SpriteRenderer.setVisible(handle: SpriteHandle, visible: boolean)
	if handle.visible ~= visible then
		handle.visible = visible
		handle.root.Visible = visible
	end
end

function SpriteRenderer.setAlpha(handle: SpriteHandle, transparency: number)
	handle.root.ImageTransparency = transparency
end

function SpriteRenderer.destroy(handle: SpriteHandle)
	handle.root:Destroy()
end

return SpriteRenderer
