extends RefCounted
# The blueprint. The world and the map are both drawn from this data.

const W := 5
const D := 4
const FLOORS := 4
const CELL := 6.0
const FH := 4.0
const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]
const START := Vector3i(2, 0, 0)
const EXIT := Vector3i(4, 3, 0)
# Stairs go from floor f up to f + 1 in column STAIR_X[f].
const STAIR_X := [0, 4, 0]
const LOCK_COLORS := ["RED", "BLUE", "GREEN"]
const TYPES := ["Kitchen", "Bathroom", "Bedroom", "Living Room", "Library", "Bedroom",
	"Dining Room", "Study", "Bathroom", "Bedroom", "Store Room", "Kitchen"]

var links := {}      # [a, b] -> door index, or -1 for an open passage
var doors := []      # {a, b, lock}
var rooms := {}      # cell -> room name
var key_rooms := []
var note_rooms := []
var stair_doors := {}  # door index -> floor whose stairs it guards
var hanuman_room: Vector3i

func generate(seed_value := 2026):
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	links.clear()
	doors.clear()
	rooms.clear()
	stair_doors.clear()
	for f in FLOORS:
		for x in W:
			for y in D:
				var c := Vector3i(x, y, f)
				rooms[c] = "Stairs" if is_stair(c) else TYPES[(x * 3 + y * 5 + f * 2) % TYPES.size()]
		for x in [0, 4]:
			if is_stair(Vector3i(x, 1, f)):
				_link(Vector3i(x, 1, f), Vector3i(x, 2, f), false)
		# A random walk that reaches every room on this floor.
		var start := Vector3i(2, 0, f)
		var seen := {start: true}
		var stack := [start]
		while stack:
			var c: Vector3i = stack.back()
			var options := []
			for d in DIRS:
				if inside(c + d) and not seen.has(c + d) and not goes_up(c + d):
					options.append(c + d)
			if options.is_empty():
				stack.pop_back()
				continue
			var n: Vector3i = options[rng.randi() % options.size()]
			for o in options:
				if links.has([c, o]):
					n = o
			if not links.has([c, n]):
				_link(c, n, true)
			seen[n] = true
			stack.append(n)
	# Each staircase going up has exactly one door, and it needs that floor's key.
	for f in 3:
		var x: int = STAIR_X[f]
		var inside_cell := Vector3i(x, 1, f)
		var outside := Vector3i(1 if x == 0 else 3, 1, f)
		_link(outside, inside_cell, true)
		doors[links[[outside, inside_cell]]].lock = LOCK_COLORS[f]
		stair_doors[links[[outside, inside_cell]]] = f
	# Extra doors make loops, so you can get away from them.
	for i in 24:
		var a := Vector3i(rng.randi() % W, rng.randi() % D, i % FLOORS)
		var b: Vector3i = a + DIRS[rng.randi() % 4]
		if inside(b) and not links.has([a, b]) and not goes_up(a) and not goes_up(b):
			_link(a, b, true)
	# Where each floor's key and note are.
	var wanted := ["Living Room", "Kitchen", "Library", "Bedroom"]
	key_rooms.clear()
	note_rooms = [START]
	for f in FLOORS:
		var choice := Vector3i(-1, -1, -1)
		for c in rooms:
			if c.z == f and rooms[c] == wanted[f] and c != START and (f != 0 or c != EXIT):
				choice = c
		key_rooms.append(choice)
		if f > 0:
			# The note waits next to where you come up the stairs.
			var x: int = STAIR_X[f - 1]
			for y in [1, 2]:
				for n in neighbours(Vector3i(x, y, f)):
					if rooms[n] != "Stairs" and n != choice and note_rooms.size() == f:
						note_rooms.append(n)
	var hanuman_candidates: Array[Vector3i] = []
	for c in rooms:
		if c.z == 2 and rooms[c] != "Stairs" and not c in key_rooms and not c in note_rooms:
			hanuman_candidates.append(c)
	if not hanuman_candidates.is_empty():
		var hanuman_rng := RandomNumberGenerator.new()
		hanuman_rng.randomize()
		hanuman_room = hanuman_candidates[hanuman_rng.randi_range(0, hanuman_candidates.size() - 1)]

func goes_up(c: Vector3i) -> bool:
	return c.z < 3 and c.x == STAIR_X[c.z] and (c.y == 1 or c.y == 2)

func _link(a: Vector3i, b: Vector3i, with_door: bool):
	var id := -1
	if with_door:
		id = doors.size()
		doors.append({"a": a, "b": b, "lock": ""})
	links[[a, b]] = id
	links[[b, a]] = id

func is_stair(c: Vector3i) -> bool:
	if c.y != 1 and c.y != 2:
		return false
	for f in 3:
		if c.x == STAIR_X[f] and (c.z == f or c.z == f + 1):
			return true
	return false

func inside(c: Vector3i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < D

func neighbours(c: Vector3i) -> Array:
	var out := []
	for d in DIRS:
		if links.has([c, c + d]):
			out.append(c + d)
	return out

func center(c: Vector3i) -> Vector3:
	return Vector3((c.x - 2) * CELL, c.z * FH, -c.y * CELL)

# p is a point at floor level or up to half a floor above or below it.
func cell_of(p: Vector3) -> Vector3i:
	return Vector3i(clampi(roundi(p.x / CELL) + 2, 0, W - 1), clampi(roundi(-p.z / CELL), 0, D - 1),
		clampi(roundi(p.y / FH), 0, FLOORS - 1))

# Path on one floor. `usable` says whether a door index may be passed.
func path(a: Vector3i, b: Vector3i, usable: Callable) -> Array:
	var parent := {a: a}
	var queue := [a]
	while queue:
		var c: Vector3i = queue.pop_front()
		if c == b:
			var out := []
			while c != a:
				out.push_front(c)
				c = parent[c]
			return out
		for n in neighbours(c):
			if not parent.has(n) and usable.call(links[[c, n]]):
				parent[n] = c
				queue.append(n)
	return []
