--!strict
-- A small signal: Connect returns a connection with Disconnect, Fire calls every handler in order.
-- Lua tables pass through unchanged (a BindableEvent would copy them).

export type Connection = { Disconnect: (self: Connection) -> (), Connected: boolean }
export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	Destroy: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local handlers: { (T...) -> () } = {}
	local signal = {} :: any

	function signal.Connect(_self, fn: (T...) -> ()): Connection
		table.insert(handlers, fn)
		local connection = { Connected = true } :: any
		function connection.Disconnect(c)
			if not c.Connected then
				return
			end
			c.Connected = false
			local index = table.find(handlers, fn)
			if index then
				table.remove(handlers, index)
			end
		end
		return connection
	end

	function signal.Fire(_self, ...: T...)
		-- A copy, so a handler that disconnects itself doesn't skip the next one.
		for _, fn in table.clone(handlers) do
			local ok, err = pcall(fn :: any, ...)
			if not ok then
				warn("[Veil Menu] " .. tostring(err))
			end
		end
	end

	function signal.Destroy(_self)
		table.clear(handlers)
	end

	return signal
end

return Signal
