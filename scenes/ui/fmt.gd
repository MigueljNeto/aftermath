class_name Fmt
extends RefCounted
## Formatação de números para a interface (vírgula decimal, como no Go: ui/theme.go).

const COLOR_GOOD := Color(0.55, 0.85, 0.55)
const COLOR_BAD := Color(0.95, 0.45, 0.4)
const COLOR_MUTED := Color(0.7, 0.7, 0.72)


## Quantidade em estoque: parte inteira (o jogador nunca vê "120,9" de comida).
static func amount(v: float) -> String:
	return str(floori(v + 1e-9))


## Saldo com sinal e 1 casa decimal: "+2,5", "−9,6", "0".
static func signed(v: float) -> String:
	if absf(v) < 0.05:
		return "0"
	var text: String = ("%.1f" % absf(v)).replace(".", ",")
	return ("+" if v > 0.0 else "−") + text


## Inteiro com separador de milhar: 6604 → "6.604".
static func thousands(n: int) -> String:
	var digits: String = str(absi(n))
	var out: String = ""
	while digits.length() > 3:
		out = "." + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out


static func percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


static func sign_color(v: float) -> Color:
	if absf(v) < 0.05:
		return COLOR_MUTED
	return COLOR_GOOD if v > 0.0 else COLOR_BAD


## "50 materiais, 15 combustível" (só os recursos com valor).
static func cost(bag: ResourceBag) -> String:
	return bag.describe()


## Número com 1 casa decimal e vírgula: 1.4 → "1,4"; sem sinal.
static func decimal(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


## Motivo de recusa como frase: "a expedição já está voltando" → "A expedição já está voltando."
static func sentence(text: String) -> String:
	if text == "":
		return ""
	return text.substr(0, 1).to_upper() + text.substr(1) + ("" if text.ends_with(".") else ".")
