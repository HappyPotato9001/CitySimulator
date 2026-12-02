--!strict
return function(width: number, height: number): (number, number, boolean)
	local side = (0.48 - width) / 2
	local overhead = 0.84 - height
	return side, overhead, side >= 0 and overhead >= 0
end
