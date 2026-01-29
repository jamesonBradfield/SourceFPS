# Movement Physics Tuning Guide

This guide explains every parameter available in the in-game **Physics Tweaker**. Use this to understand how to craft specific movement feels, from "floaty space shooter" to "tight competitive arena".

## 🏃 Ground Movement

| Parameter | Default | Description | Impact on Feel |
| :--- | :--- | :--- | :--- |
| **Ground Speed** | `6.0` | Maximum running speed on the floor. | Base pace of the game. Higher = faster sprints. |
| **Ground Accel** | `40.0` | How fast you reach max speed from a standstill. | **Responsiveness.** High = instant start (CoD). Low = heavy/momentum build-up (Mech). |
| **Friction** | `6.0` | How fast you slow down when releasing keys. | **Tightness.** High = stop on a dime (CS:GO). Low = slippery/ice (Quake). |
| **Stop Speed** | `0.5` | Minimum speed threshold for friction application. | Prevents sliding forever at tiny speeds. Keep low usually. |

---

## 🐇 Air Physics (The Fun Part)

This is where the magic happens. These settings control bunnyhopping and air strafing.

| Parameter | Default | Description | Impact on Feel |
| :--- | :--- | :--- | :--- |
| **Jump Impulse** | `4.5` | Initial upward velocity when jumping. | Jump height. |
| **Air Accel** | `500.0` | How fast you can change direction in mid-air. | **Strafing Sharpness.** <br>• **Low (10-100):** Smooth, wide arcs (Quake 3/Source). <br>• **High (500+):** Sharp, snappy turns (Titanfall/Apex). |
| **Air Speed Lim** | `2.0` | "Wishspeed" cap while airborne. | **Gain Potential.** Controls how easily you gain speed by strafing. <br>• **Low (0.5-1.0):** Hard to gain speed (CS:GO). <br>• **High (1.5+):** Easy to accelerate (Quake/Titanfall). |
| **Bhop Buffer** | `0.1` | Time window (seconds) to queue a jump before landing. | **Forgiveness.** Higher = easier to hit perfect bhops without frame-perfect timing. |

---

## 🏋️ Gym Settings

Use the Procedural Gym to stress-test your settings.

| Parameter | Description |
| :--- | :--- |
| **Start Gap** | Distance of the first gap (in meters/units). |
| **Increment** | How much the gap widens with each platform. |
| **Count** | Number of platforms to generate. |
| **Plat Size X/Z** | Dimensions of the landing pad. A smaller **Z** (depth) makes timing much harder. |

---

## 🧪 Tuning Recipes

Try these presets to emulate classic games:

### 1. The "Tactical Shooter" (CS-like)
*   **Ground Speed:** 5.0
*   **Friction:** 5.0
*   **Air Accel:** 12.0 (Very low!)
*   **Air Speed Limit:** 0.5
*   **Result:** Precise ground movement, very limited air control. Strafing is subtle.

### 2. The "Arena Shooter" (Quake-like)
*   **Ground Speed:** 7.0
*   **Friction:** 4.0 (Slightly slippery)
*   **Air Accel:** 100.0
*   **Air Speed Limit:** 0.85
*   **Result:** Fast, smooth bunnyhopping. Requires consistent rhythmic strafing to gain speed.

### 3. The "Pilot" (Titanfall-like)
*   **Ground Speed:** 6.0
*   **Air Accel:** 800.0 (Extremely high)
*   **Air Speed Limit:** 2.5
*   **Auto Jump:** ON
*   **Result:** Snappy mid-air direction changes. You can turn 90 degrees instantly without losing momentum. Explosive speed gain.

---

## 🎮 Controls

*   **Move:** WASD / Left Stick
*   **Look:** Mouse / Right Stick
*   **Jump:** Space / A / Cross
*   **Toggle Tweaker:** Tab / Start / Esc
