class_name SimulationPhases
extends RefCounted
# Фиксированный порядок фаз симуляции. Значения кратны 10, чтобы оставлять
# промежутки для будущих систем без перенумерации.

const COMMANDS: int = 0
const CLIMATE: int = 10
const EVOLUTION: int = 20
const CIVILIZATION: int = 30
const ECONOMY: int = 40
const TECHNOLOGY: int = 50
const POLITICS: int = 60
const MILITARY: int = 70
const CHARACTER: int = 80
