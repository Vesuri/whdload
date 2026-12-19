; CPU-only render tables follow the slave's code and small globals.
; Keep these reservations outside the instruction ranges that use
; 16-bit PC-relative references to the original slave's data.
_epic_radar_wide_pixels
	dcb.b	EPIC_RADAR_WIDE_PIXELS,0
_epic_radar_dot_pixels
	dcb.b	EPIC_RADAR_DOT_PIXELS,0
_epic_radar_dot_coords
	dcb.b	EPIC_RADAR_DOT_COORDS,0
_epic_radar_wide_coords
	dcb.b	EPIC_RADAR_WIDE_COORDS,0
_epic_gear_strokes
	dcb.b	EPIC_GEAR_STROKE_CAPACITY*EPIC_GEAR_STROKE_BYTES,0
_epic_actor_records
	dcb.b	EPIC_ACTOR_SIZE*EPIC_ACTOR_COUNT,0
_epic_actor_limit
_epic_shot_records
	dcb.b	EPIC_SHOT_CAPACITY*EPIC_SHOT_BYTES,0
_epic_shot_limit
_epic_retired_shots
	dcb.b	EPIC_SHOT_CAPACITY*EPIC_RETIRED_SHOT_BYTES,0
_epic_retired_shot_limit
_epic_retired_shot_list
	dcb.l	EPIC_SHOT_CAPACITY+1,0
_epic_projection_saves
	dcb.b	EPIC_PROJECT_SAVE_BYTES*EPIC_PROJECT_SAVE_COUNT,0
_epic_projection_limit
