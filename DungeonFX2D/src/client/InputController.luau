--!strict
-- InputController.luau
-- 8방향 이동, 마우스 조준, 3연타 공격, 대시, 4종 스킬(Q/E/R/F), 게임패드 및 모바일 가상 조이스틱 통합 입력 관리

local UserInputService = game:GetService("UserInputService")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local InputController = {}
InputController.__index = InputController

export type InputController = typeof(setmetatable({}, InputController))

function InputController.new()
	local self = setmetatable({
		_keys = {} :: { [Enum.KeyCode]: boolean },
		_joyX = 0,
		_joyY = 0,
		_gamepadX = 0,
		_gamepadY = 0,
		_mouseActive = false,
		_queued = {
			attack = false,
			dash = false,
			skill1 = false,
			skill2 = false,
			skill3 = false,
			skill4 = false,
			pause = false,
			choice = 0,
		},
		_attackHeld = false,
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

			if code == Enum.KeyCode.Escape or code == Enum.KeyCode.P then
				self._queued.pause = true
				return
			end

			if code == Enum.KeyCode.One then
				self._queued.choice = 1
			elseif code == Enum.KeyCode.Two then
				self._queued.choice = 2
			elseif code == Enum.KeyCode.Three then
				self._queued.choice = 3
			end

			if gameProcessed then
				return
			end

			if code == Enum.KeyCode.J or code == Enum.KeyCode.Z then
				self._queued.attack = true
				self._attackHeld = true
			elseif code == Enum.KeyCode.Space or code == Enum.KeyCode.LeftShift or code == Enum.KeyCode.K then
				self._queued.dash = true
			elseif code == Enum.KeyCode.Q then
				self._queued.skill1 = true
			elseif code == Enum.KeyCode.E then
				self._queued.skill2 = true
			elseif code == Enum.KeyCode.R then
				self._queued.skill3 = true
			elseif code == Enum.KeyCode.F then
				self._queued.skill4 = true
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not gameProcessed and self._gameplayActive then
				self._mouseActive = true
				self._queued.attack = true
				self._attackHeld = true
			end
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			local code = input.KeyCode
			self._keys[code] = true
			if code == Enum.KeyCode.ButtonX or code == Enum.KeyCode.ButtonR2 then
				self._queued.attack = true
				self._attackHeld = true
			elseif code == Enum.KeyCode.ButtonA or code == Enum.KeyCode.ButtonL1 then
				self._queued.dash = true
			elseif code == Enum.KeyCode.ButtonY then
				self._queued.skill1 = true
			elseif code == Enum.KeyCode.ButtonB then
				self._queued.skill2 = true
			elseif code == Enum.KeyCode.ButtonR1 then
				self._queued.skill3 = true
			elseif code == Enum.KeyCode.ButtonL2 then
				self._queued.skill4 = true
			elseif code == Enum.KeyCode.ButtonStart then
				self._queued.pause = true
			end
		end
	end)

	local endedConn = UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local code = input.KeyCode
			self._keys[code] = false
			if code == Enum.KeyCode.J or code == Enum.KeyCode.Z then
				self._attackHeld = false
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			self._attackHeld = false
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			local code = input.KeyCode
			self._keys[code] = false
			if code == Enum.KeyCode.ButtonX or code == Enum.KeyCode.ButtonR2 then
				self._attackHeld = false
			end
		end
	end)

	local changedConn = UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			self._mouseActive = true
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 and input.KeyCode == Enum.KeyCode.Thumbstick1 then
			local x = input.Position.X
			local y = -input.Position.Y -- 위쪽 스틱 = -Y (화면 위)
			if math.sqrt(x * x + y * y) > 0.25 then
				self._gamepadX = x
				self._gamepadY = y
			else
				self._gamepadX = 0
				self._gamepadY = 0
			end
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
	self._joyX = 0
	self._joyY = 0
	self._attackHeld = false
	self._queued.attack = false
	self._queued.dash = false
	self._queued.skill1 = false
	self._queued.skill2 = false
	self._queued.skill3 = false
	self._queued.skill4 = false
	self._queued.pause = false
	self._queued.choice = 0
end

function InputController:setTouchJoystick(nx: number, ny: number)
	self._joyX = nx
	self._joyY = ny
	if nx ~= 0 or ny ~= 0 then
		self._mouseActive = false
	end
end

function InputController:triggerTouchAction(action: string, isDown: boolean)
	if isDown then
		self._mouseActive = false
		if action == "attack" then
			self._queued.attack = true
			self._attackHeld = true
		elseif action == "dash" then
			self._queued.dash = true
		elseif action == "skill1" then
			self._queued.skill1 = true
		elseif action == "skill2" then
			self._queued.skill2 = true
		elseif action == "skill3" then
			self._queued.skill3 = true
		elseif action == "skill4" then
			self._queued.skill4 = true
		end
	else
		if action == "attack" then
			self._attackHeld = false
		end
	end
end

function InputController:getMoveVector(): (number, number)
	local x = 0
	local y = 0
	if self._keys[Enum.KeyCode.A] or self._keys[Enum.KeyCode.Left] or self._keys[Enum.KeyCode.DPadLeft] then
		x -= 1
	end
	if self._keys[Enum.KeyCode.D] or self._keys[Enum.KeyCode.Right] or self._keys[Enum.KeyCode.DPadRight] then
		x += 1
	end
	if self._keys[Enum.KeyCode.W] or self._keys[Enum.KeyCode.Up] or self._keys[Enum.KeyCode.DPadUp] then
		y -= 1
	end
	if self._keys[Enum.KeyCode.S] or self._keys[Enum.KeyCode.Down] or self._keys[Enum.KeyCode.DPadDown] then
		y += 1
	end

	if x ~= 0 or y ~= 0 then
		local len = math.sqrt(x * x + y * y)
		return x / len, y / len
	end

	if self._joyX ~= 0 or self._joyY ~= 0 then
		return self._joyX, self._joyY
	end

	if self._gamepadX ~= 0 or self._gamepadY ~= 0 then
		local len = math.sqrt(self._gamepadX * self._gamepadX + self._gamepadY * self._gamepadY)
		return self._gamepadX / len, self._gamepadY / len
	end

	return 0, 0
end

function InputController:getMouseVirtualPos(viewport: Frame): (boolean, number, number)
	if not self._mouseActive or UserInputService.TouchEnabled then
		return false, 0, 0
	end
	local absPos = viewport.AbsolutePosition
	local absSize = viewport.AbsoluteSize
	if absSize.X <= 1 or absSize.Y <= 1 then
		return false, 0, 0
	end
	local loc = UserInputService:GetMouseLocation()
	local nx = (loc.X - absPos.X) / absSize.X
	local ny = (loc.Y - absPos.Y) / absSize.Y
	if nx < 0 or nx > 1 or ny < 0 or ny > 1 then
		return false, 0, 0
	end
	return true, nx * Config.VIRTUAL_WIDTH, ny * Config.VIRTUAL_HEIGHT
end

function InputController:consumeAttack(): boolean
	local v = self._queued.attack or self._attackHeld
	self._queued.attack = false
	return v
end

function InputController:consumeDash(): boolean
	local v = self._queued.dash
	self._queued.dash = false
	return v
end

function InputController:consumeSkill(slot: number): boolean
	if slot == 1 then
		local v = self._queued.skill1
		self._queued.skill1 = false
		return v
	elseif slot == 2 then
		local v = self._queued.skill2
		self._queued.skill2 = false
		return v
	elseif slot == 3 then
		local v = self._queued.skill3
		self._queued.skill3 = false
		return v
	elseif slot == 4 then
		local v = self._queued.skill4
		self._queued.skill4 = false
		return v
	end
	return false
end

function InputController:consumePause(): boolean
	local v = self._queued.pause
	self._queued.pause = false
	return v
end

function InputController:consumeRelicChoice(): number
	local v = self._queued.choice
	self._queued.choice = 0
	return v
end

function InputController:destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return InputController
