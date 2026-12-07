--!strict
-- FxPlayer.luau
-- patch-gg/pixelfx에서 추출된 19종 멀티프레임 도트 VFX 애니메이션 재생기

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SpriteManifest = require(Shared:WaitForChild("SpriteManifest"))
local SpriteRenderer = require(script.Parent:WaitForChild("SpriteRenderer"))

local FxPlayer = {}
FxPlayer.__index = FxPlayer

export type FxOptions = {
	layer: string?, -- "floor" | "top"
	rotation: number?,
	facing: number?,
	scale: number?,
	zIndex: number?,
	tint: Color3?,
	followFn: (() -> (number, number))?,
}

export type LoopHandle = {
	setWorldPos: (x: number, y: number) -> (),
	setRotation: (deg: number) -> (),
	setFacing: (facing: number) -> (),
	setVisible: (visible: boolean) -> (),
	destroy: () -> (),
}

type ActiveFx = {
	animKey: string,
	anim: SpriteManifest.AnimEntry,
	x: number,
	y: number,
	rotation: number,
	facing: number,
	scale: number,
	elapsed: number,
	frameIndex: number,
	isLoop: boolean,
	visible: boolean,
	destroyed: boolean,
	followFn: (() -> (number, number))?,
	handle: SpriteRenderer.SpriteHandle,
}

function FxPlayer.new(floorFxLayer: Frame, topFxLayer: Frame)
	return setmetatable({
		_floorLayer = floorFxLayer,
		_topLayer = topFxLayer,
		_active = {} :: { ActiveFx },
	}, FxPlayer)
end

function FxPlayer:_createInternal(animKey: string, worldX: number, worldY: number, isLoop: boolean, opts: FxOptions?): ActiveFx?
	local anim = SpriteManifest.Animations[animKey]
	if not anim then
		warn("[FxPlayer] Unknown pixelfx animation:", animKey)
		return nil
	end

	local o = opts or {}
	local parentLayer = if o.layer == "floor" then self._floorLayer else self._topLayer
	local defaultZ = if o.layer == "floor" then 8 else 26
	local handle = SpriteRenderer.createRawSprite(parentLayer, o.zIndex or defaultZ, "FX_" .. animKey)

	if o.tint then
		SpriteRenderer.setTint(handle, o.tint)
	end
	local rot = o.rotation or 0
	if rot ~= 0 then
		SpriteRenderer.setRotation(handle, rot)
	end

	local f1 = anim.frames[1]
	local facing = if o.facing == -1 then -1 else 1
	SpriteRenderer.setSheetFrame(handle, anim.sheet, f1.x, f1.y, f1.w, f1.h, facing)

	local item: ActiveFx = {
		animKey = animKey,
		anim = anim,
		x = worldX,
		y = worldY,
		rotation = rot,
		facing = facing,
		scale = o.scale or 1,
		elapsed = 0,
		frameIndex = 1,
		isLoop = isLoop,
		visible = true,
		destroyed = false,
		followFn = o.followFn,
		handle = handle,
	}
	table.insert(self._active, item)
	return item
end

function FxPlayer:spawnOneShot(animKey: string, worldX: number, worldY: number, opts: FxOptions?)
	self:_createInternal(animKey, worldX, worldY, false, opts)
end

function FxPlayer:spawnLoop(animKey: string, worldX: number, worldY: number, opts: FxOptions?): LoopHandle
	local item = self:_createInternal(animKey, worldX, worldY, true, opts)
	return {
		setWorldPos = function(nx: number, ny: number)
			if item and not item.destroyed then
				item.x = nx
				item.y = ny
			end
		end,
		setRotation = function(deg: number)
			if item and not item.destroyed then
				item.rotation = deg
				SpriteRenderer.setRotation(item.handle, deg)
			end
		end,
		setFacing = function(facing: number)
			if item and not item.destroyed then
				item.facing = if facing == -1 then -1 else 1
			end
		end,
		setVisible = function(visible: boolean)
			if item and not item.destroyed then
				item.visible = visible
				SpriteRenderer.setVisible(item.handle, visible)
			end
		end,
		destroy = function()
			if item and not item.destroyed then
				item.destroyed = true
			end
		end,
	}
end

function FxPlayer:update(dt: number, camX: number, camY: number)
	for i = #self._active, 1, -1 do
		local item = self._active[i]
		if item.destroyed then
			SpriteRenderer.destroy(item.handle)
			table.remove(self._active, i)
			continue
		end

		item.elapsed += dt
		local anim = item.anim
		local count = #anim.frames
		local rawIdx = math.floor(item.elapsed * anim.fps) + 1

		if not item.isLoop and rawIdx > count then
			SpriteRenderer.destroy(item.handle)
			table.remove(self._active, i)
			continue
		end

		local idx = ((rawIdx - 1) % count) + 1
		if idx ~= item.frameIndex then
			item.frameIndex = idx
		end

		local f = anim.frames[idx]
		SpriteRenderer.setSheetFrame(item.handle, anim.sheet, f.x, f.y, f.w, f.h, item.facing)

		if item.followFn then
			local fx, fy = item.followFn()
			item.x = fx
			item.y = fy
		end

		local pivotX = if item.facing == -1 then (1 - anim.pivotX) else anim.pivotX
		local dw = anim.w * item.scale
		local dh = anim.h * item.scale
		SpriteRenderer.setVirtualPivot(item.handle, item.x - camX, item.y - camY, dw, dh, pivotX, anim.pivotY)
	end
end

function FxPlayer:syncPositions(camX: number, camY: number)
	for _, item in ipairs(self._active) do
		if not item.destroyed then
			if item.followFn then
				local fx, fy = item.followFn()
				item.x = fx
				item.y = fy
			end
			local anim = item.anim
			local pivotX = if item.facing == -1 then (1 - anim.pivotX) else anim.pivotX
			local dw = anim.w * item.scale
			local dh = anim.h * item.scale
			SpriteRenderer.setVirtualPivot(item.handle, item.x - camX, item.y - camY, dw, dh, pivotX, anim.pivotY)
		end
	end
end

function FxPlayer:clearAll()
	for _, item in ipairs(self._active) do
		SpriteRenderer.destroy(item.handle)
	end
	table.clear(self._active)
end

return FxPlayer
