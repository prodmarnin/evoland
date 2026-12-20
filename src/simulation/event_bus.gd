class_name EventBus
extends RefCounted
# Синхронная доставка событий-фактов подписчикам (UI, звук, аналитика).
# Лог ограничен, чтобы не расти бесконечно за долгую симуляцию.

const MAX_LOG_ENTRIES: int = 256

var _subscribers: Dictionary = {}
var _log: Array[Dictionary] = []


func subscribe(topic: StringName, callback: Callable) -> void:
	if callback.is_null():
		return
	var list: Array = _subscribers.get(topic, [])
	if not list.has(callback):
		list.append(callback)
	_subscribers[topic] = list


func unsubscribe(topic: StringName, callback: Callable) -> void:
	var list: Array = _subscribers.get(topic, [])
	var idx := list.find(callback)
	if idx != -1:
		list.remove_at(idx)
	if list.is_empty():
		_subscribers.erase(topic)
	else:
		_subscribers[topic] = list


func publish(topic: StringName, payload: Dictionary) -> void:
	_log.append({"topic": topic, "payload": payload.duplicate(true)})
	if _log.size() > MAX_LOG_ENTRIES:
		_log.pop_front()
	var listeners: Array = _subscribers.get(topic, [])
	for callback in listeners.duplicate():
		if callback is Callable and callback.is_valid():
			callback.call(payload)


func log_entries() -> Array[Dictionary]:
	return _log.duplicate(true)


func clear_log() -> void:
	_log.clear()
