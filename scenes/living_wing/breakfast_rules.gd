extends RefCounted
## The toast loop is the Day 2 breakfast task. Other days retain their own meals.


static func is_open() -> bool:
	return GameState.day == 2 and GameState.phase == GameState.Phase.DAY \
		and GameState.current_tasks.has("cook") and not GameState.current_tasks.get("cook", false) \
		and (not GameState.day2_cemetery_pending() or GameState.day2_stage >= GameState.Day2Stage.BREAKFAST)
