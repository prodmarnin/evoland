class_name CommandBus
extends RefCounted
# Очередь команд: валидация и применение в порядке поступления на границе тика.

var _queue: Array[ICommand] = []


func submit(command: ICommand) -> void:
	if command != null:
		_queue.append(command)


func pending_count() -> int:
	return _queue.size()


func apply_pending(ctx: ISimulationContext) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var pending: Array[ICommand] = _queue.duplicate()
	_queue.clear()
	for command in pending:
		var cmd_type: StringName = command.command_type()
		var cmd_source: StringName = command.source()
		var error: StringName = command.validate(ctx)
		if error != &"":
			results.append({"ok": false, "type": cmd_type, "source": cmd_source, "error": error})
		else:
			command.apply(ctx)
			results.append({"ok": true, "type": cmd_type, "source": cmd_source, "error": &""})
	return results


func serialize() -> Array:
	var out: Array = []
	for command in _queue:
		out.append({"type": command.command_type(), "source": command.source()})
	return out


func deserialize(items: Array) -> bool:
	# Конкретные команды восстанавливаются обработчиками/игровой логикой, не шиной.
	if items.is_empty():
		_queue.clear()
		return true
	return false
