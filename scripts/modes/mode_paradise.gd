extends "res://scripts/modes/mode_cortisol.gd"
## PARADISE MODE node — the reward for winning Oxytocin Mode.
##
## Only TWO meters live here: serotonin and oxytocin. Cortisol and dopamine
## are not in play at all (no pressure, no drain, no day-end from either,
## no phone — the phone's whole job was topping up dopamine). Oxytocin
## drains at the default dopamine rate and only zero ends the day.
##
## ROSTER ENTRY ONLY for the rest: Paradise gameplay (exploring, hobbies)
## is NOT built yet. Until it is, the base sim runs underneath with just
## these two meters. The win flow unlocks it; the main menu shows the card.


func mode_id() -> int:
	return ModeManager.Mode.PARADISE


func hud_tag() -> String:
	return "🌴 PARADISE"


func cortisol_enabled() -> bool:
	## Paradise has no cortisol meter.
	return false


func dopamine_enabled() -> bool:
	## Paradise has no dopamine meter — and no phone to top it up.
	return false


func oxytocin_enabled() -> bool:
	## Paradise has oxytocin: it drains and zero ends the day.
	return true


func run_tier(id: String) -> int:
	## Paradise: EVERY upgrade is unlocked at max tier, no purchase needed.
	## upgrade_tier() takes max(permanent, run), so returning max here
	## makes every catalog product's effects active. Non-catalog ids fall
	## back to the base run tiers (there are none).
	if not _UPGRADE_DEFS.def(id).is_empty():
		return _UPGRADE_DEFS.max_tier()
	return super.run_tier(id)
