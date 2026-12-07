--!strict
-- InputController.luau
-- 키보드, 마우스, 게임패드, 모바일 가상 터치 패드 입력을 하나로 통합 관리합니다.

local UserInputService = game:GetService("UserInputService")

local InputController = {}
InputController.__index = InputController

export type InputController = typeof(setmetatable({}, InputController))

function InputController.new()
	local self = setmetatable({
		_keys = {} :: { [Enum.KeyCode]: boolean },
		_touch = {
			left = false,
			right = false,
			down = false,
			jump = false,
			attack = false,
			pogo = false,
		},
		_gamepadMoveX = 0,
		_gamepadDown = false,
		_jumpQueued = false,
		_attackQueued = false,
		_pogoQueued = false,
		_pauseQueued = false,
		_gameplayActive = false,
		_connections = {} :: { RBXScriptConnection },
	}, InputController)

	self:_bindEvents()
	return self
end

function InputController:_bindEvents()
	local beganConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local code = input.KeyCode
			self._keys[code] = true

			if code == Enum.KeyCode.Escape or code == Enum.KeyCode.P or code == Enum.KeyCode.ButtonStart then
				self._pauseQueued = true
				return
			end

			if gameProcessed then
				return
			end

			if code == Enum.KeyCode.Space or code == Enum.KeyCode.Z or code == Enum.KeyCode.K or code == Enum.KeyCode.W or code == Enum.KeyCode.Up then
				self._jumpQueued = true
			elseif code == Enum.KeyCode.J or code == Enum.KeyCode.X then
				self._attackQueued = true
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not gameProcessed and self._gameplayActive then
				self._attackQueued = true
			end
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			local code = input.KeyCode
			self._keys[code] = true
			if code == Enum.KeyCode.ButtonA then
				self._jumpQueued = true
			elseif code == Enum.KeyCode.ButtonX or code == Enum.KeyCode.ButtonR2 then
				self._attackQueued = true
			elseif code == Enum.KeyCode.ButtonStart then
				self._pauseQueued = true
			end
		end
	end)

	local endedConn = UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Keyboard or input.UserInputType == Enum.UserInputType.Gamepad1 then
			self._keys[input.KeyCode] = false
		end
	end)

	local changedConn = UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local x = input.Position.X
			local y = input.Position.Y
			self._gamepadMoveX = if math.abs(x) > 0.25 then (if x > 0 then 1 else -1) else 0
			self._gamepadDown = y < -0.45
		end
	end)

	table.insert(self._connections, beganConn)
	table.insert(self._connections, endedConn)
	table.insert(self._connections, changedConn)
end

function InputController:setGameplayActive(active: boolean)
	self._gameplayActive = active
	if not active then
		self:resetTransient()
	end
end

function InputController:resetTransient()
	self._jumpQueued = false
	self._attackQueued = false
	self._pogoQueued = false
	self._pauseQueued = false
	self._touch.left = false
	self._touch.right = false
	self._touch.down = false
	self._touch.jump = false
	self._touch.attack = false
	self._touch.pogo = false
end

function InputController:setTouchButton(name: string, isDown: boolean)
	local prev = (self._touch :: { [string]: boolean })[name]
	if prev == nil then
		return
	end
	(self._touch :: { [string]: boolean })[name] = isDown
	if isDown and not prev then
		if name == "jump" then
			self._jumpQueued = true
		elseif name == "attack" then
			self._attackQueued = true
		elseif name == "pogo" then
			self._pogoQueued = true
		end
	end
end

function InputController:getMoveX(): number
	local move = 0
	if self._keys[Enum.KeyCode.A] or self._keys[Enum.KeyCode.Left] or self._keys[Enum.KeyCode.DPadLeft] or self._touch.left then
		move -= 1
	end
	if self._keys[Enum.KeyCode.D] or self._keys[Enum.KeyCode.Right] or self._keys[Enum.KeyCode.DPadRight] or self._touch.right then
		move += 1
	end
	if move == 0 and self._gamepadMoveX ~= 0 then
		move = self._gamepadMoveX
	end
	return math.clamp(move, -1, 1)
end

function InputController:isDownHeld(): boolean
	return self._keys[Enum.KeyCode.S] == true
		or self._keys[Enum.KeyCode.Down] == true
		or self._keys[Enum.KeyCode.DPadDown] == true
		or self._gamepadDown
		or self._touch.down
end

function InputController:isJumpHeld(): boolean
	return self._keys[Enum.KeyCode.Space] == true
		or self._keys[Enum.KeyCode.Z] == true
		or self._keys[Enum.KeyCode.K] == true
		or self._keys[Enum.KeyCode.W] == true
		or self._keys[Enum.KeyCode.Up] == true
		or self._keys[Enum.KeyCode.ButtonA] == true
		or self._touch.jump
end

function InputController:consumeJumpPressed(): boolean
	local v = self._jumpQueued
	self._jumpQueued = false
	return v
end

function InputController:consumeAttackPressed(): boolean
	local v = self._attackQueued
	self._attackQueued = false
	return v
end

function InputController:consumePogoPressed(): boolean
	local v = self._pogoQueued
	self._pogoQueued = false
	return v
end

function InputController:consumePausePressed(): boolean
	local v = self._pauseQueued
	self._pauseQueued = false
	return v
end

function InputController:destroy()
	for _, conn in ipairs(self._connections) do
		conn:Disconnect()
	end
	table.clear(self._connections)
end

return InputController
