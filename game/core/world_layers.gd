class_name WorldLayers
extends RefCounted

const TERRAIN: int = 1
const ROAD: int = 2
const BUILDINGS: int = 4
const PROPS: int = 8
const VEHICLES: int = 16
const TRIGGERS: int = 32
const STATIC_MASK: int = TERRAIN | ROAD | BUILDINGS | PROPS
const VEHICLE_MASK: int = STATIC_MASK | VEHICLES
