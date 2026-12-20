class_name BadmintonPhysics
extends Resource

@export var gravity: float = 12.8
@export var shuttle_drag_x: float = 1.52        # Natural feather drag: crisp launch, then smooth readable arc!
@export var shuttle_drag_y: float = 1.40        # Terminal fall velocity ~ -g/k = -9.14 m/s (calm & readable!)
@export var shuttle_radius: float = 0.14
@export var net_height: float = 1.55            # Regulation BWF 1.55m net!
@export var net_thickness: float = 0.12

@export var move_speed: float = 6.45
@export var sprint_mult: float = 1.20
@export var jump_velocity: float = 6.15
@export var player_gravity: float = 21.0

@export var stand_hit_reach_x: float = 1.75
@export var stand_hit_reach_y: float = 2.05
@export var air_hit_reach: float = 2.15
@export var hit_cooldown: float = 0.30
@export var hit_buffer_window: float = 0.18
@export var hitstop_smash: float = 0.038
