# The camera at a wall

The camera looks over the right shoulder of the kolver, from 4.5 m behind it, and never goes through a wall. With the back to a wall it comes
close. What of the kolver is then less than about a metre from the camera thins out, until it is gone at half a metre, so the player sees what
lies ahead. With a wall on the right hand the camera has no room at the shoulder and slides behind the back; then a soft hole opens in the
kolver around the crosshair. Its shadow stays. The kolvers of others thin out close to the camera as well.

## Sub-features

- `camera-near`: close to the camera the kolver is glass, and then gone.
- `camera-hole`: behind its back there is a hole around the crosshair, open as far as the camera left the shoulder.
- `camera-back`: with room behind it all of the kolver is there again.

## How to get to it (user POV)

- Stand with the back, or the right shoulder, against a wall, a house or a tower.

## Driving it with drive.slarp

Preconditions:

- A level with a flat wall. The scenario puts three of them on the test range (`# in thuis/proefbaan:`).

Proven scenario: `scenarios/camera_muur.txt`.

- **Back to the wall.** `move 0 0 2.7 0` with a wall at z 3.3: the screenshot shows the board and the table through the hat.
- **Wall on the right.** `view_open` is more than 0.3; the legs are there, and the head is glass.
- **Room again.** `view_open` is 0, and the kolver is whole.

## Gotchas

- `view_open` only tells of the hole. That the kolver thins out near the camera is in the screenshots alone.
- A `shot` is made of 40 pictures of one moment. To see it as it is while one moves, use `VERIFY_REALTIME=1`.
- The numbers are `gone_at`, `whole_at` and `hole` of the `kijker` in `wereld/waarden/kolver.slarp`.
