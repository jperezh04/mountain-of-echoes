<div align="center">

<img src="icon.png" alt="Mountain of Echoes" width="96" />

# Mountain of Echoes

**Asciende. Escucha el eco. Despierta la cumbre.**

Videojuego 2D de plataformas de precisión, exploración top-down de sigilo y narrativa ramificada desarrollado en **Godot 4.7.2**, con **IA adaptativa que aprende tus hábitos y transforma el escenario en tiempo real**.

![Godot](https://img.shields.io/badge/Godot-4.7.2_GL_Compatibility-478CBF?logo=godotengine&logoColor=white)
![Lenguaje](https://img.shields.io/badge/Lenguaje-GDScript_2.0-74c7ec)
![Estado](https://img.shields.io/badge/Estado-Release_1.0-43aa8b)
![Metodología](https://img.shields.io/badge/Metodolog%C3%ADa-SUM_(41%2F41_Hecho)-94e2d5)
![Tests](https://img.shields.io/badge/Pruebas_Headless-116%2F116_OK-2ec4b6)

[El juego](#-el-juego) · [Arquitectura](#-arquitectura-del-sistema) · [Equipo y Reparto de Tareas](#-equipo-de-desarrollo-y-reparto-de-tareas) · [Metodología SUM](#-metodología-sum) · [Ejecutar](#-ejecutar-el-proyecto) · [Evaluación GUESS-18](#-evaluación-ux-guess-18)

</div>

---

## 🌨️ El juego

Tras tres lunas sin lluvia, el Consejo del valle culpó a **Abel** cuando no regresó de la montaña. Su hermano menor (el **Panda Rojo**) asciende con el arpa rota para descubrir la verdad detrás de las cisternas selladas, sobrevivir al Abismo y despertar el Santuario de la Cumbre.

### Campaña completa (4 capítulos + 2 minijuegos + 3 finales pixel-art)

| Capítulo | Escena | Género y Mecánica Principal | Escala / Destacado |
| :--- | :--- | :--- | :--- |
| **01 · El Paso de los Guardianes** | `moe_editable/level1_pass.tscn` | Plataformas 2D (5 actos) | `8,528 px`, hielo, viento, corrientes, puentes móviles/quebradizos, 3 runas, 7 ecos, 5 hitos y **cámara secreta del Arcade**. |
| **02 · El Abismo de la Sombra** | `moe_editable/shadow_abyss_level.tscn` | Sigilo Top-Down de terror | Laberinto `2048×1408`, **A\*** dinámico (`AStarGrid2D` Octile), Boids, estamina, escondites, Amuleto de Abel y decisión moral. |
| **03 · El Santuario de la Cumbre** | `moe_editable/level3_sanctuary.tscn` | Plataformas 2D + Miniboss | `7,760 px` (5 tramos ascendentes), **Director IA a potencia máxima** y encuentro contra **El Eco de la Duda** (entrada `⚠ WARNING` + chat RPG de 6 líneas + combate en fases). |
| **04 · El Escape de la Montaña** | `moe_editable/level4_escape.tscn` | Persecución de alta tensión | `8,976 px` (5 tramos), muro de **Avalancha adaptativo**, estalactitas escalonadas y 6 guardianes. |
| **Epílogos Pixel-Art (3 Finales)** | `moe_editable/ending_epilogue.tscn` | Cinemática interactiva | **Final 1 (Feliz · Amanecer)**, **Final 2 (Político · Noche)** y **Final 3 (Sombrío)** según pruebas halladas y decisión moral. |
| **Minijuegos Integrados** | `catcade.tscn` / `fnaf_nightmare_minigame.tscn` | Balística 2D / Supervivencia 8-bit | **The Battle Cat-a-Pult** (3 niveles, Euler simpléctico, desbloquea skin *Red Nyanko Ranger*) y **Pesadilla FNaF Boids 8-bit** (`1/100` al perder las 3 vidas, `[F4]`, `1987` o `ABEL`). |

---

## 🧠 Sistemas de IA y Mecánicas Clave

- **Director IA de Aprendizaje de Hábitos (`telemetry.gd` + `level.gd` + `env_zone.gd` + `moving_platform.gd`):** activo en **Nivel 01, 03 y 04** con refuerzo y decaimiento online. Detecta 5 hábitos repetitivos y modifica directamente el escenario:
  - `jump_spam` → **gravedad pesada** (`1.18x–1.26x`), corrientes debilitadas y persecución predictiva.
  - `dash_spam` → **hielo más resbaladizo**, vientos en contra más fuertes, recarga lenta y contraataque anti-dash.
  - `speed_rush` → **plataformas móviles aceleradas**, placas quebradizas más frágiles, Sombra más rápida y estalactitas predictivas.
  - `camper` → **ráfagas más frecuentes**, congelación progresiva y mayor detección de guardianes.
  - `stomp_spam` → **gravedad baja flotante** (`0.87x–0.90x`) y coronas de espinas en guardianes.
  - *Aliento Sereno:* suaviza gravedad, hielo y viento si el jugador muere 2+ veces seguidas.
- **Guardianes (`guardian.gd`):** máquina de estados (`WANDER`, `SEEK`, `RETURN`, `STUNNED`) con *Steering Behaviors* de Craig Reynolds e inspección en vivo con `F3`.
- **Sombra del Eco (`echo_shadow.gd`):** cola temporal FIFO que reproduce el recorrido del jugador con retraso dinámico.
- **Sombra del Abismo (`topdown_shadow_astar.gd`):** navegación **A\*** con heurística Octile, pesos dinámicos por linternas/campanas y enjambre **Boids** (`murmur_boid.gd`).
- **Síntesis de Audio Procedural (`voice_synth.gd`):** generación PCM 16-bit en tiempo real para voces, estática CRT y ambiente.
- **Persistencia en Disco (`game_progress.gd`):** guarda capítulos desbloqueados, runas, vestigios, hábitos aprendidos, finales, skin y audio en `user://mountain_of_echoes_save.json`.

---

## 🏗️ Arquitectura del Sistema

```mermaid
flowchart TD
    Menu["main_menu.tscn / main_menu.gd\nMenú · Selector · Perfil · Skins"] -->|Nueva / Continuar| L1["Nivel 01: level1_pass.tscn\n5 Actos · 8,528 px · Arcade Secreto"]
    L1 -->|Recreativa Secreta| Cat["Minijuego: catcade.tscn\nBalística Euler · Skin Nyanko"]
    L1 -->|Colapso del Puente| L2["Nivel 02: shadow_abyss_level.tscn\nTop-Down A* · Boids · Amuleto"]
    L2 -->|Ascenso| L3["Nivel 03: level3_sanctuary.tscn\n5 Tramos · Miniboss El Eco de la Duda"]
    L3 -->|Deshielo del Altar| L4["Nivel 04: level4_escape.tscn\n5 Tramos · Avalancha 8,976 px"]
    L4 -->|Llegada al Valle| Epi["ending_epilogue.tscn\n3 Epílogos Pixel-Art"]

    L1 & L3 & L4 <--> AI["TelemetryManager + Director IA\nGravedad · EnvZone · Moving/Crumble · Guardianes"]
    L1 & L2 & L3 & L4 -->|0/3 Vidas · 1/100 ó F4| FNAF["fnaf_nightmare_minigame.tscn\n8-bit Boids + Estática CRT"]
    Menu & L1 & L2 & L3 & L4 <--> Save["GameProgress\nuser://mountain_of_echoes_save.json"]
```

---

## 👥 Equipo de Desarrollo y Reparto de Tareas

El desarrollo completo de **Mountain of Echoes** fue ejecutado por **3 integrantes** coordinados en el repositorio de GitHub y el tablero oficial **[Mountain of Echoes - SUM](https://github.com/users/jperezh04/projects/1)** (**41 issues registradas, 41/41 en estado `Hecho`**):

| Integrante | Usuario GitHub | Rol Principal | Tareas Asignadas (Issues) | Carga Total |
| :--- | :--- | :--- | :--- | :---: |
| **Jeremy** | [@jperezh04](https://github.com/jperezh04) | **Arquitectura, Diseño de Niveles y Sistemas Core** | `#1`, `#2`, `#5`, `#7`, `#8`, `#10`, `#12`, `#13`, `#18`, `#29`, `#31`, `#38`, `#39`, `#41`, `#43`, `#48` | **16 tareas · 52 SP** |
| **Anette Gallegos** | [@Anette-Gallegos](https://github.com/Anette-Gallegos) | **UI/UX, Arte Visual, Narrativa, Jugador y Persistencia** | `#3`, `#4`, `#6`, `#16`, `#17`, `#18`, `#26`, `#27`, `#30`, `#33`, `#34`, `#36`, `#38`, `#39`, `#42`, `#44`, `#46`, `#48` | **18 tareas · 57 SP** |
| **Diego Nina** | [@DiegoNiS](https://github.com/DiegoNiS) | **Inteligencia Artificial, Física/Audio y QA Automatizado** | `#9`, `#11`, `#13`, `#14`, `#15`, `#18`, `#28`, `#29`, `#30`, `#32`, `#35`, `#37`, `#39`, `#40`, `#45`, `#47`, `#48` | **17 tareas · 59 SP** |

### Desglose de responsabilidades por integrante

- **Jeremy (`@jperezh04`):** configuración del repositorio, CI y tablero SUM (`#1`, `#2`); habilidad de dash (`#5`); diseño graybox, controlador general, peligros y prototipo del Nivel 01 (`#7`, `#8`, `#10`, `#12`); escena top-down editable y auto-tiling celular del Nivel 02 (`#31`); expansión a 5 actos de Nivel 01, Nivel 03 con Altar y creación del Nivel 04 con avalancha dinámica (`#41`, `#43`); co-desarrollo de Guardianes (`#13`), Catcade (`#29`), documentación maestra (`#38`, `#48`) y QA (`#18`, `#39`).
- **Anette Gallegos (`@Anette-Gallegos`):** curaduría y dirección artística (`#3`, `#34`, `#44` — auroras, paralaje 3D, squash & stretch, epílogos pixel-art e ícono copo de nieve); movimiento, salto, muerte, checkpoints y jugador Top-Down con estamina y Amuleto (`#4`, `#6`, `#33`); Menú Principal, HUD de telemetría, sistema de skins persistentes y guardado en disco `GameProgress` (`#16`, `#26`, `#27`, `#42`); arco narrativo completo de Abel, flashbacks, trampas de rencor, entrada `WARNING` + chat interactivo del Miniboss y 3 finales (`#17`, `#30`, `#36`, `#46`); documentación y QA (`#18`, `#38`, `#39`, `#48`).
- **Diego Nina (`@DiegoNiS`):** flujo jugable y cámara (`#9`, `#11`); IA de Guardianes Reynolds, Sombra del Eco FIFO y Sombra del Abismo con **A\*** Octile + pesos dinámicos (`#13`, `#14`, `#32`); sistema adaptativo de telemetría, aprendizaje online de hábitos en todos los stages, Miniboss *El Eco de la Duda*, 3 vidas y minijuego FNaF Boids 8-bit (`#15`, `#40`, `#45`); resortera balística con Euler simpléctico y niveles destructibles de Cat-a-Pult (`#28`, `#29`); sintetizador procedural PCM 16-bit (`#35`); pruebas automatizadas headless (`116/116 OK`), depuración y compilación Release Windows (`#18`, `#37`, `#39`, `#47`, `#48`).

---

## 📋 Metodología SUM

El proyecto aplicó **SUM (*Scrum-based Unified Methodology* para desarrollo de videojuegos)** con seguimiento en **[GitHub Projects (Mountain of Echoes - SUM)](https://github.com/users/jperezh04/projects/1)** y columnas de flujo `Product Backlog → Por hacer → En progreso → En Prueba → Hecho`.

| Fase SUM | Iteraciones | Enfoque y Entregables Principales | Issues |
| :--- | :---: | :--- | :---: |
| **1. Concepto** | Iteración 1 | Visión del juego, estética invernal, curaduría de assets y diseño graybox del Nivel 01. | `#3`, `#8` |
| **2. Planificación** | Iteración 1 y 5 | Repositorio, CI, estructura Godot 4.7.2, flujo jugable, alcance de cierre y persistencia. | `#1`, `#2`, `#9`, `#41`, `#42` |
| **3. Elaboración** | Iteraciones 1–6 | Núcleo jugable, IA (Reynolds, FIFO, A\*, Boids, Director IA en todos los stages), Menú/Skins, Cat-a-Pult, Nivel 02 Top-Down, Audio PCM, Nivel 03+Miniboss, Nivel 04 Avalancha y Pulido Visual. | `#4–#7`, `#10–#17`, `#26–#29`, `#31–#35`, `#40`, `#43–#45` |
| **4. Gestión de Riesgos** | Iteración 4 | Balance de justicia en sigilo Top-Down, arquitectura narrativa y prevención de bloqueos. | `#30` |
| **5. Beta** | Iteraciones 1, 5 y 6 | Playtesting completo, flashbacks y canon unificado de Abel, chat del Miniboss, suite headless `116/116 OK` y build Release `.exe`. | `#18`, `#36`, `#37`, `#39`, `#46`, `#47` |
| **6. Cierre** | Iteraciones 5 y 6 | Documentación técnica maestra, instrumento de evaluación UX **GUESS-18**, memoria de Metodología SUM y entrega final. | `#38`, `#48` |

---

## 🚀 Ejecutar el proyecto

### Desde el ejecutable Windows (Release 1.0)
Descarga y ejecuta `MountainOfEchoes.exe` (archivo único autocontenido con `.pck` e ícono embebidos, sin instalación adicional).

### Desde Godot Engine 4.7.2 (`GL Compatibility`)
1. Clona el repositorio:
   ```bash
   git clone https://github.com/jperezh04/mountain-of-echoes.git
   cd mountain-of-echoes
   ```
2. Importa `project.godot` en **Godot 4.7.2** y pulsa **F5** (inicia en `res://moe_editable/ui/main_menu.tscn`).

### Controles Principales
| Acción | Tecla |
| :--- | :--- |
| Moverse | `A / D` o `← / →` *(+ `W / S` en Nivel 02 Top-Down)* |
| Saltar / Avanzar diálogo | `Espacio`, `W` o `↑` |
| Dash / Correr (Nivel 02) | `Shift` |
| Interactuar / Esconderse (Nivel 02) | `E` |
| Depuración de IA (vectores/estados) | `F3` |
| Silenciar música / Pausa / Reiniciar | `M` · `Esc` · `R` |

---

## 📊 Evaluación UX (GUESS-18) y Entregables

- **Instrumento de Evaluación UX:** [`Instrumento_Evaluacion_GUESS18_Mountain_of_Echoes.docx`](Instrumento_Evaluacion_GUESS18_Mountain_of_Echoes.docx) — Escala validada **GUESS-18** (Keebler et al., 2020; Phan et al., 2016) con identidad visual del juego, 9 subescalas, regla de inversión de `Q8` y hoja de calificación.
- **Memoria de Metodología SUM y Proyecto Final:** [`Metodologia_SUM_y_Proyecto_Final_Mountain_of_Echoes.pdf`](Metodologia_SUM_y_Proyecto_Final_Mountain_of_Echoes.pdf) — Documento entregable con fases SUM, arquitectura, enlaces del proyecto y reparto de tareas de los 3 integrantes.
- **Tablero Oficial SUM:** https://github.com/users/jperezh04/projects/1

---

## 🎨 Créditos y Licencias

- **Terreno Four Seasons:** RottingPixels (`moe_editable/art/ROTTING_PIXELS.txt`)
- **Pack de recursos y efectos:** Brackeys / Asbjørn Thirslund (`moe_editable/art/BRACKEYS_LICENSE.txt`, CC0)
- **Música de nivel:** Sofia Thirslund / Brackeys; tema principal *Arpa de Abel*
- **Tipografías UI:** Cinzel / Space Grotesk (`moe_editable/ui/fonts/`)

---

## 📚 Referencias Bibliográficas y Técnicas (IEEE)

- [1] N. Acerenza *et al.*, "Una metodología para desarrollo de videojuegos (SUM)," en *Proc. 38.º JAIIO / Simposio Argentino de Ingeniería de Software (ASSE)*, Univ. de la República (UdelaR), Uruguay, 2009.
- [2] P. E. Hart, N. J. Nilsson, y B. Raphael, "A formal basis for the heuristic determination of minimum cost paths," *IEEE Trans. Syst. Sci. Cybern.*, vol. 4, no. 2, pp. 100–107, jul. 1968.
- [3] R. Hunicke, "The case for dynamic difficulty adjustment in games," en *Proc. ACM SIGCHI Int. Conf. Advances in Computer Entertainment Technology (ACE)*, Valencia, España, 2005, pp. 429–433.
- [4] J. R. Keebler, W. J. Shelstad, D. C. Smith, B. S. Chaparro, y M. H. Phan, "Validation of the GUESS-18: A short version of the Game User Experience Satisfaction Scale (GUESS)," *J. Usability Stud.*, vol. 16, no. 1, pp. 49–62, nov. 2020.
- [5] M. H. Phan, J. R. Keebler, y B. S. Chaparro, "The development and validation of the Game User Experience Satisfaction Scale (GUESS)," *Human Factors*, vol. 58, no. 8, pp. 1217–1247, dic. 2016.
- [6] C. W. Reynolds, "Flocks, herds, and schools: A distributed behavioral model," *ACM SIGGRAPH Comput. Graph.*, vol. 21, no. 4, pp. 25–34, ago. 1987.
- [7] C. W. Reynolds, "Steering behaviors for autonomous characters," en *Proc. Game Developers Conf. (GDC)*, San José, CA, EE. UU., 1999, pp. 763–782.
- [8] J. Linietsky, A. Manzur, y Godot Engine Contributors, *Godot Engine*, ver. 4.7.2, 2026. [En línea]. Disponible: https://godotengine.org
- [9] Brackeys, A. Thirslund, S. Thirslund, y RottingPixels, *Brackeys Platformer Bundle (CC0) & Four Seasons Tileset*, 2024. [Recursos digitales]. Licencias documentadas en el repositorio del proyecto.

---

<div align="center">

**Mountain of Echoes · Release 1.0** — Desarrollado con Metodología SUM por Jeremy, Anette Gallegos y Diego Nina.

</div>
