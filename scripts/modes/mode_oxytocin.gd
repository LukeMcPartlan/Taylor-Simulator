extends "res://scripts/modes/mode_cortisol.gd"
## OXYTOCIN MODE node — Cortisol Mode with an oxytocin meter and a remote
## control for Luke. Press Q near him and he teleports to the nearest open
## chore and does it (costs 50 oxytocin); talking to him gives +10.
## Oxytocin starts at 50, drains at the default dopamine rate, and the day
## ends on the spot at zero — maxing out is fine. The dopamine drain
## penalty still applies here (dopamine drains at its base rate and zero
## ends the day, same as everywhere).


func mode_id() -> int:
	return ModeManager.Mode.OXYTOCIN


func hud_tag() -> String:
	return "💞 OXYTOCIN"


func dopamine_enabled() -> bool:
	## Oxytocin Mode re-enables dopamine (Classic disables it): the
	## dopamine drain penalty still applies here.
	return true


func oxytocin_enabled() -> bool:
	## GameState.oxytocin_enabled() reads this hook: the meter drains and
	## can end the day only in this mode.
	return true


func luke_chore_duty() -> bool:
	## GameState.luke_chore_duty_enabled() reads this hook: Q near Luke
	## sends him to do a chore, only in this mode.
	return true
