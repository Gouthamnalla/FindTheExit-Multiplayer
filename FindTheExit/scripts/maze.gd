extends RefCounted
# Grid of identical rooms. The fixed seed gives every player the same map.

const SIZE := 5
const CELL := 10.0
const START := Vector2i(2, 0)
const KEY := Vector2i(0, 3)
const EXIT := Vector2i(4, 4)
const GHOST := Vector2i(2, 4)

var links := {}

func generate(seed_value := 2026):
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	links.clear()
	var visited := {START: true}
	var stack: Array[Vector2i] = [START]
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var options: Array[Vector2i] = []
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if inside(n) and not visited.has(n):
				options.append(n)
		if options.is_empty():
			stack.pop_back()
			continue
		var next := options[rng.randi_range(0, options.size() - 1)]
		connect_cells(c, next)
		visited[next] = true
		stack.append(next)
	# A few extra doors create loops, so the player can escape the spirit.
	for i in range(6):
		var a := Vector2i(rng.randi_range(0, SIZE - 2), rng.randi_range(0, SIZE - 2))
		connect_cells(a, a + (Vector2i.RIGHT if i % 2 == 0 else Vector2i.DOWN))

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE

func connect_cells(a: Vector2i, b: Vector2i):
	links[[a, b]] = true
	links[[b, a]] = true

func is_open(a: Vector2i, b: Vector2i) -> bool:
	return links.has([a, b])

func center(c: Vector2i) -> Vector3:
	return Vector3((c.x - 2) * CELL, 0.0, -c.y * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi(p.x / CELL) + 2, 0, SIZE - 1),
		clampi(roundi(-p.z / CELL), 0, SIZE - 1))

# Next point to move to on the way from one position to another.
func next_point(from: Vector3, to: Vector3) -> Vector3:
	var a := cell_of(from)
	var b := cell_of(to)
	if a == b:
		return to
	var parent := {b: b}
	var queue: Array[Vector2i] = [b]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if is_open(c, n) and not parent.has(n):
				parent[n] = c
				queue.append(n)
	var step: Vector2i = parent[a]
	var door := (center(a) + center(step)) * 0.5
	# Line up with the doorway first, then go through it.
	var off_line := absf(from.z - door.z) if a.y == step.y else absf(from.x - door.x)
	if off_line > 0.4:
		return center(a)
	return center(step)
