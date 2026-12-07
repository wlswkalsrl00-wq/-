--!strict
-- SpriteRenderer.luau
-- 네모 블록 폴백 없이 실제 CC0 도트 스프라이트 시트만 렌더링합니다.
-- 1) SpriteManifest.Sheets에 업로드된 rbxassetid://가 있으면 해당 클라우드 텍스처를 사용하고,
-- 2) 아직 업로드 전("rbxassetid://0")이면 EmbeddedSheets에 패킹된 CC0 원본 PNG 픽셀을
--    AssetService:CreateEditableImage로 1회 디코딩하여 ImageLabel.ImageContent에 연결합니다.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SpriteManifest = require(Shared:WaitForChild("SpriteManifest"))
local EmbeddedSheets = require(Shared:WaitForChild("EmbeddedSheets"))

local SpriteRenderer = {}

export type SpriteHandle = {
	root: ImageLabel,
	currentKey: string,
	facing: number,
	visible: boolean,
}

-- 시트별 EditableImage(Content) 캐시 (5개 시트를 최초 1회만 생성하여 모든 ImageLabel이 공유)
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
				"[PixelBlade2D] EditableImage 로드 안내: 배포된 게임에서는 Game Settings -> Security -> Allow Mesh / Image APIs를 켜거나, assets/spritesheets/*.png를 업로드해 SpriteManifest.Sheets에 rbxassetid를 넣어주세요. 상세:",
				contentOrErr
			)
		end
		return nil
	end
end

function SpriteRenderer.createSprite(parent: GuiObject, initialKey: string, zIndex: number?): SpriteHandle
	local image = Instance.new("ImageLabel")
	image.Name = initialKey
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.ScaleType = Enum.ScaleType.Stretch
	image.ResampleMode = Enum.ResamplerMode.Pixelated
	image.ZIndex = zIndex or 1
	image.Parent = parent

	local handle: SpriteHandle = {
		root = image,
		currentKey = "",
		facing = 1,
		visible = true,
	}

	SpriteRenderer.setSprite(handle, initialKey, 1)
	return handle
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
	handle.facing = dir

	if SpriteManifest.hasUploadedSheet(entry.sheet) then
		handle.root.Image = SpriteManifest.Sheets[entry.sheet]
	else
		local runtimeContent = getRuntimeSheetContent(entry.sheet)
		if runtimeContent then
			(handle.root :: any).ImageContent = runtimeContent
		end
	end

	if dir == -1 then
		handle.root.ImageRectOffset = Vector2.new(entry.x + entry.w, entry.y)
		handle.root.ImageRectSize = Vector2.new(-entry.w, entry.h)
	else
		handle.root.ImageRectOffset = Vector2.new(entry.x, entry.y)
		handle.root.ImageRectSize = Vector2.new(entry.w, entry.h)
	end
end

function SpriteRenderer.setVirtualRect(handle: SpriteHandle, px: number, py: number, w: number, h: number)
	local sx = math.round(px) / Config.VIRTUAL_WIDTH
	local sy = math.round(py) / Config.VIRTUAL_HEIGHT
	local sw = w / Config.VIRTUAL_WIDTH
	local sh = h / Config.VIRTUAL_HEIGHT
	handle.root.Position = UDim2.fromScale(sx, sy)
	handle.root.Size = UDim2.fromScale(sw, sh)
end

function SpriteRenderer.setScaleRect(handle: SpriteHandle, sx: number, sy: number, sw: number, sh: number)
	handle.root.Position = UDim2.fromScale(sx, sy)
	handle.root.Size = UDim2.fromScale(sw, sh)
end

function SpriteRenderer.setVisible(handle: SpriteHandle, visible: boolean)
	if handle.visible ~= visible then
		handle.visible = visible
		handle.root.Visible = visible
	end
end

function SpriteRenderer.setAlpha(handle: SpriteHandle, transparency: number)
	handle.root.ImageTransparency = transparency
	if transparency >= 0.99 then
		handle.root.Visible = false
	else
		handle.root.Visible = handle.visible
	end
end

function SpriteRenderer.destroy(handle: SpriteHandle)
	handle.root:Destroy()
end

return SpriteRenderer
