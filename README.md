# Batwing

A 2D space arcade game made with Godot 4.4. Pilot the Batwing, shoot incoming enemies, and collect their drops to build your score.

## Run the game

Open this folder as a project in Godot 4.4 or later, then press **F6** to run the main scene or **F5** to run the project.

## Controls

- **WASD** or **Arrow keys** — move
- The ship fires automatically
- **R** or **Enter** — restart after game over
- Click **Start** or **Settings** in the main menu
- In Settings, click the resolution to cycle through options, then choose **Apply**

## Enemies and pickups

- **Red enemy** — standard enemy; drops a shard worth 25 points
- **Green enemy** — moves faster; drops an emerald worth 100 points
- **Purple enemy** — weaves from side to side; drops a seeker power-up
- **Yellow star enemy** — drops a nova power-up
- **Seeker power-up** — lasts 10 seconds and turns every fourth shot into a missile that homes toward the nearest enemy
- **Nova power-up** — lasts 10 seconds and fires a ring of 16 damaging yellow bullets immediately, then repeats every 2.5 seconds
- **Glowing blue orb** — appears occasionally; collecting it surrounds the ship with a phase shield that absorbs one enemy collision
- Destroying any enemy also awards 10 points

The default game window is 2560 × 1440. Settings offers common resolutions from 1280 × 720 through 3840 × 2160. The gameplay area remains a fixed 1280 × 720, so changing the window size does not increase the playable area or enemy spawn width. Your best score is saved locally.
