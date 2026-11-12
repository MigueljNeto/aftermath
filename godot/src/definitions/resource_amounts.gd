class_name ResourceAmounts
extends Resource
## Quantidades de recursos editáveis no inspetor (custos, consumo…).
## Na simulação, use `to_bag()`: ResourceBag é o tipo de trabalho.

@export var food: float = 0.0
@export var materials: float = 0.0
@export var fuel: float = 0.0
@export var medicine: float = 0.0
@export var ammo: float = 0.0


func to_bag() -> ResourceBag:
	return ResourceBag.of(food, materials, fuel, medicine, ammo)


static func make(f: float, m: float, fu: float, me: float, a: float) -> ResourceAmounts:
	var r := ResourceAmounts.new()
	r.food = f
	r.materials = m
	r.fuel = fu
	r.medicine = me
	r.ammo = a
	return r
