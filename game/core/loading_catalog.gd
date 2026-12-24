class_name LoadingCatalog
extends RefCounted

const CARD_PATHS: Array[String] = [
	"res://game/ui/loading/time.tres",
	"res://game/ui/loading/clouds.tres",
	"res://game/ui/loading/fajana.tres",
	"res://game/ui/loading/tajogaite.tres"
]

static func count() -> int:
	return CARD_PATHS.size()

static func card(index: int) -> LoadingCard:
	return load(CARD_PATHS[posmod(index, count())]) as LoadingCard
