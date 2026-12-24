extends RefCounted
## Model sheet pixel survey: 387 px from tyre floor to cab roof = 2.2 m.
const METRES_PER_PIXEL := 2.2 / 387.0
const BODY_SCALE := Vector3(0.879, 1.0, 0.955)
const CAB_SCALE := Vector3(0.879, 1.0, 0.835)
const CAB_OFFSET := Vector3(0, 0, -0.194)
const BED_SCALE := Vector3(0.879, 1.0, 1.147)
const BED_OFFSET := Vector3(0, 0, -0.305)
const TYRE_RADIUS := 0.395
const TYRE_HALF_WIDTH := 0.205
const TRACK_CENTER := 0.72
const FRONT_AXLE := -0.62
const REAR_AXLE := 0.81
