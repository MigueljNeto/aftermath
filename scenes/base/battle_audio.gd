class_name BattleAudio
extends Node2D
## Sons do combate visível na base (arquivos de `tools/sfx_art.py` em assets/sfx).
## Cada som sai na posição da figura (panorâmica pela tela). Limites por tipo e no total
## evitam a parede de som numa horda grande; tom e volume variam um pouco a cada vez.
## Pausado ou com a base fora da tela, nada toca e o que tocava congela.

const DIR := "res://assets/sfx/"
## tipo → [volume em dB, vozes ao mesmo tempo, intervalo mínimo em s]
const KINDS := {
	&"tiro_soldado": [-6.0, 4, 0.11],
	&"tiro_rebelde": [-7.0, 3, 0.15],
	&"impacto": [-10.0, 4, 0.05],
	&"morte_humano": [-4.0, 3, 0.15],
	&"morte_zumbi": [-5.0, 3, 0.12],
	&"zumbi_gemido": [-9.0, 3, 0.6],
	&"zumbi_grunhido": [-8.0, 2, 0.4],
}
const MAX_VOICES: int = 16

var muted: bool = false
var _streams: Dictionary[StringName, Array] = {}
var _players: Array[AudioStreamPlayer2D] = []
var _kind_of: Dictionary[AudioStreamPlayer2D, StringName] = {}
var _last: Dictionary[StringName, float] = {}
var _clock: float = 0.0
## Sorteio só do áudio (não mexe no das figuras).
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 7
	for kind: StringName in KINDS:
		var list: Array[AudioStream] = []
		var i: int = 1
		while ResourceLoader.exists("%s%s_%d.wav" % [DIR, kind, i]):
			list.append(load("%s%s_%d.wav" % [DIR, kind, i]))
			i += 1
		_streams[kind] = list
	for _i: int in MAX_VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 4000.0
		p.attenuation = 0.6
		p.panning_strength = 0.8
		add_child(p)
		_players.append(p)


func _process(delta: float) -> void:
	_clock += delta


func _exit_tree() -> void:
	stop_all()
	for p: AudioStreamPlayer2D in _players:
		p.stream = null


## Toca um som do tipo em `at` (coordenadas da camada), com chance `chance`.
## Devolve se tocou.
func play(kind: StringName, at: Vector2, chance: float = 1.0) -> bool:
	if muted or not KINDS.has(kind):
		return false
	if chance < 1.0 and rng.randf() >= chance:
		return false
	var list: Array = _streams.get(kind, [])
	if list.is_empty():
		return false
	var cfg: Array = KINDS[kind]
	var volume: float = cfg[0]
	var limit: int = cfg[1]
	var gap: float = cfg[2]
	if _clock - _last.get(kind, -INF) < gap or playing(kind) >= limit:
		return false
	var p: AudioStreamPlayer2D = _free_player()
	if p == null:
		return false
	_last[kind] = _clock
	_kind_of[p] = kind
	p.stream = list[rng.randi_range(0, list.size() - 1)]
	p.position = at
	p.volume_db = volume + rng.randf_range(-2.0, 0.0)
	p.pitch_scale = rng.randf_range(0.93, 1.07)
	p.stream_paused = false
	p.play()
	return true


## Quantos sons do tipo estão tocando ("" = todos).
func playing(kind: StringName = &"") -> int:
	var n: int = 0
	for p: AudioStreamPlayer2D in _players:
		if p.playing and not p.stream_paused and (kind == &"" or _kind_of.get(p, &"") == kind):
			n += 1
	return n


## Congela (ou retoma) o que está tocando e bloqueia sons novos.
func set_muted(value: bool) -> void:
	if value == muted:
		return
	muted = value
	for p: AudioStreamPlayer2D in _players:
		if p.playing or p.stream_paused:
			p.stream_paused = value


func stop_all() -> void:
	for p: AudioStreamPlayer2D in _players:
		p.stop()
		p.stream_paused = false


func _free_player() -> AudioStreamPlayer2D:
	for p: AudioStreamPlayer2D in _players:
		if not p.playing and not p.stream_paused:
			return p
	return null
