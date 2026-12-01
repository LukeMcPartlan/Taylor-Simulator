extends "res://scripts/modes/mode_cortisol.gd"
## PARADISE MODE node — the reward for winning Oxytocin Mode.
##
## ROSTER ENTRY ONLY: Paradise gameplay (exploring, hobbies) is NOT built
## yet. Until it is, this node adds no gameplay overrides — the base sim
## (Cortisol Mode rules) runs underneath, exactly like mode_cortisol.gd.
## The win flow unlocks it; the main menu shows the card; starting it just
## plays the base game until Luke builds the real Paradise systems.


func mode_id() -> int:
	return ModeManager.Mode.PARADISE


func hud_tag() -> String:
	return "🌴 PARADISE"
