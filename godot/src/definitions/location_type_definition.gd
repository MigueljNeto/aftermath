class_name LocationTypeDefinition
extends Resource
## Tipo de local de interesse (hospital abandonado, supermercado…).

@export var id: StringName
@export var display_name: String
@export_multiline var description: String
## Se uma expedição pode recolher recursos aqui (Fase 4).
@export var lootable: bool = true
@export_group("Marcador no mapa (provisório)")
## Até haver ícones de pixel art, o mapa desenha um círculo com esta cor e símbolo.
@export var marker_color: Color = Color.WHITE
@export var marker_symbol: String = "?"
