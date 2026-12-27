# Touch and gestures

`touch_contacts()` lists the fingers on a touch screen. `current_gesture()` tells you what
they are doing, or what the left mouse button is doing when no finger is down. Both read
the state of the latest poll, in library and [host](events.md) mode.
[Declarations](gestures.jai) · [Gamepads](gamepads.md) · [Keyboard and mouse](input.md)

```jai
draw_fingers :: () {
    for mrknlib.touch_contacts() draw_marker(it.id, it.x, it.y);
}

turn_page :: (page: *s64) {
    if mrknlib.current_gesture().kind == {
        case .SWIPE_LEFT;  page.* += 1;
        case .SWIPE_RIGHT; page.* -= 1;
    }
}
```

`draw_marker` stands for your own procedure.

## Contacts

`touch_contacts() -> [] Touch_Contact` returns one entry for each finger, in the order the
fingers landed. There is no limit on their number.

- `id` stays the same until that finger lifts. Ids start at 1 and are not reused while the
  window is open. After 2147483647 they start again at 1 and skip the ids of fingers that
  are down.
- `x` and `y` are logical window units with y down. The
  [pointer transform](input.md#mouse) does not change them.
- The library owns the list. Copy what you need after the next poll or `close_window()`.
- A finger counts when it lands in this window. Motion, lift and cancellation from
  another window have no effect. With a window ID of zero, SDL can update or end an
  existing contact on the same device with the same finger ID, but cannot start one.
- Cancellation ends a contact like a lift. A finger that lands again without lifting
  ends its old contact and starts a new one.
- A finger that lands and lifts within one poll never appears in the list. Its tap or
  swipe is still reported.
- Losing focus ends every contact and the current gesture. A finger still on the screen
  counts again once it lifts and lands.

The mouse is never a contact, and a pen acts as the mouse. A touch also moves the pointer
and presses the left button, because SDL makes mouse events from it. A game that reads
both contacts and the mouse sees such a touch twice.

## Gestures

`current_gesture() -> Gesture_State` returns one gesture and its details.

| `kind` | When |
| --- | --- |
| `.TAP` | In the poll where one finger lands, unless it already drags |
| `.DOUBLE_TAP` | The same for a second landing less than 0.3 s after the first and less than 0.03 away |
| `.HOLD` | From the next poll while the finger stays down, and as soon as a second finger lands |
| `.DRAG` | When the finger moves more than 0.3 s after it landed, until it lifts |
| `.SWIPE_RIGHT`, `_LEFT`, `_UP`, `_DOWN` | For one poll, when the finger lifts without a drag, faster than 0.2 per second on average |
| `.PINCH_IN`, `.PINCH_OUT` | When one of two fingers is 0.005 or more from its start. The fingers are closer together than at the start, or not |
| `.NONE` | Otherwise |

Distances are fractions of the window, so 0.03 is 3 percent of its width along x and 3
percent of its height along y. Times come from the timestamps of the SDL events, so a slow
frame does not change a double tap, a drag or a swipe. A [played event](recording.md#gestures)
brings its recorded time. The fourth tap in a quick row is the
second double tap.

A swipe goes right within 30 degrees of the right direction and left within 30 degrees of
the left direction. The rest is up or down.

| Field | Value |
| --- | --- |
| `hold_seconds` | Time from the start of the hold to the latest poll during `.HOLD`, else 0 |
| `drag` | Way from the landing to the finger as a fraction of the window, y down |
| `drag_angle` | Direction of that way |
| `pinch` | Way from the first finger to the second as a fraction of the window, y down |
| `pinch_angle` | Direction of that way |

- One finger fills `drag` and two fingers fill `pinch`. The other pair is 0. All fields are
  0 when `kind` is `.NONE`.
- Angles are radians from 0 up to 2π. 0 points right and π/2 points up on the screen. They
  are measured in window units, so a 45 degree movement reads π/4 in a window of any shape.
- A hold with one finger starts when it lands. A hold with two fingers starts when the
  second one lands, and again when a pinch returns to where it started.
- With two fingers, `.PINCH_IN` and `.PINCH_OUT` compare with the positions when the second
  finger landed.
- Moving two fingers side by side at one distance counts as a pinch. Rounding decides
  whether it is in or out.
- A third finger ends the gesture. So does lifting one of two fingers. The fingers that
  remain do nothing more until another finger lands.
- A finger that lands ends a gesture of the mouse. The mouse makes no gesture while a
  finger is down. The other mouse buttons never make one.

`set_enabled_gestures(gestures := ALL_GESTURES)` chooses what `current_gesture()` reports.
Combine names with `|`, or pass `.NONE` to report nothing. The recognizer keeps running, so
a swipe is found with holds turned off. The setting needs an open window and returns to
every gesture when the window closes.

```jai
mrknlib.set_enabled_gestures(.SWIPE_LEFT | .SWIPE_RIGHT);
```

None of these calls can fail. Without a window there are no contacts and no gesture, and
`set_enabled_gestures` does nothing.

## raylib names

| raylib | mrknlib |
| --- | --- |
| `GetTouchPointCount` | `touch_contacts().count` |
| `GetTouchPosition`, `GetTouchPointId` | `contacts[index]` has `x`, `y` and `id`. Check `index` against `contacts.count`. |
| `GetTouchX`, `GetTouchY` | `cast(s32) contacts[0].x`, `cast(s32) contacts[0].y` |
| `SetGesturesEnabled` | `set_enabled_gestures(gestures)` |
| `IsGestureDetected` | `current_gesture().kind == .TAP` |
| `GetGestureDetected` | `current_gesture().kind` |
| `GetGestureHoldDuration` | `current_gesture().hold_seconds` |
| `GetGestureDragVector`, `GetGestureDragAngle` | `current_gesture().drag`, `.drag_angle` |
| `GetGesturePinchVector`, `GetGesturePinchAngle` | `current_gesture().pinch`, `.pinch_angle` |

`contacts` is the result of `touch_contacts()`. The members of `Gesture` have raylib's
names and values. One call can test several, as in
`current_gesture().kind & (.PINCH_IN | .PINCH_OUT)`.

## Differences from raylib

- raylib copies the mouse into touch point 0 and reports at most 8 points. Read the mouse
  with [`pointer_position`](input.md#mouse).
- Angles are radians in window units. raylib returns degrees and first divides x by the
  width and y by the height, so 45 degrees reads as 59 in a 400 by 240 window. The same
  change moves the borders between swipe directions.
- The drag angle is there during a drag. raylib sets it only at the end of a swipe.
- Any mouse button makes a gesture in raylib.
- The pointer transform changes nothing here. raylib applies it to the position of a press
  and not to the movement after it.
- Hold time starts at the landing. raylib starts it at the next update and starts again on
  each small movement of two fingers.

These changes replace behavior that looks like a fault in raylib.

- A tap or swipe within one poll is reported. raylib misses it.
- A third finger ends the gesture. raylib keeps showing the last pinch or hold.
- The last finger left from a pinch cannot drag or swipe.
- A tap soon after a swipe, a drag or a pinch is a first tap. raylib calls it a double tap.
- Vectors and angles return to 0 when the gesture ends. raylib keeps old values.

See the [checks](../../verification/scenarios/gestures.md) for the expected results.
