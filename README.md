# rutinas

App QML para Runik: una profesora de gimnasia que, con un Timer y Qt TextToSpeech, va diciendo la rutina en voz alta.

- Al abrir pregunta quién hace gimnasia: Ricardo o Natalia.
- Círculo verde con el porcentaje de series hechas; la voz lo dice al terminar cada serie.
- Lista de series: tocando una se retoma desde ahí.
- Play / Pausa / Seguir.
- Velocidad Lento, Normal y Rápido.
- Guarda por usuario (Settings, categoría `rutinas`) la velocidad y la serie en la que iba.

Para cambiar la rutina de cada uno, editar `rutinas` y `rutinaBase()` al principio de `main.qml`.
