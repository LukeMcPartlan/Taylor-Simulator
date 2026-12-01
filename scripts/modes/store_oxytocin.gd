extends "res://scripts/modes/store_cortisol.gd"
## Taylor's LAPTOP in Oxytocin Mode: the same hardware and the same
## 6-product catalog as Cortisol/Dopamine Mode (it's the same game, only
## the oxytocin meter and Luke's chore duty are new). Thin subclass — only
## the mode gate differs, plus the one thing only THIS store sells:
## the red Kia Soul ($500). Buy it once and it's yours forever — until
## then the car doesn't exist anywhere. Drive it to the end of the road
## and you WIN, which unlocks Paradise Mode on the main menu.

const KIA_PRICE: float = 500.0


func _store_mode_id() -> int:
	return ModeManager.Mode.OXYTOCIN


func get_rows() -> Array:
	## The 6 products, plus — only in the REAL Oxytocin store — the Kia.
	var rows: Array = super.get_rows()
	var m := _mode()
	if m == null:
		return rows
	rows.append({
		"number": rows.size() + 1, "kind": "kia", "id": "kia",
		"section": "📦 AMAZON",
		"name": "Red Kia Soul — your ticket out of here",
		"desc": "Buy the car, drive it to the end of the road, and WIN. Yours forever once bought — but only in Oxytocin Mode. Winning unlocks 🌴 Paradise Mode.",
		"price": "$%d" % int(KIA_PRICE),
		"status": "OWNED" if GameState.kia_owned else "",
		"affordable": (not GameState.kia_owned) and GameState.dollars >= KIA_PRICE,
	})
	return rows


func buy_row(kind: String, id: String) -> Dictionary:
	if kind == "kia" and id == "kia":
		if _store_mode_id() != ModeManager.Mode.OXYTOCIN:
			return {"ok": false, "msg": "Click a tab, boss."}
		if GameState.kia_owned:
			return {"ok": false, "msg": "Already yours!"}
		if GameState.dollars < KIA_PRICE:
			return {"ok": false, "msg": "Need $%d" % int(KIA_PRICE)}
		GameState.add_dollars(-KIA_PRICE)
		GameState.set_kia_owned(true)
		GameState.say("TAYLOR", "The Kia is MINE! 🚗 Drive it to the end of the road!")
		return {"ok": true, "msg": "🚗 KIA DELIVERED! Walk up and press E to drive. End of the road = YOU WIN."}
	return super.buy_row(kind, id)
