import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

Window {
    id: app
    width: Qt.platform.os === 'android' ? 640 : 608
    height: Qt.platform.os === 'android' ? 480 : 1080
    visible: true
    title: "Rutinas"
    color: 'black'

    property bool appRotated: Qt.platform.os === 'android' ? Screen.width > Screen.height : Screen.width < Screen.height
    property int fs: !appRotated ? width * 0.05 : height * 0.05

    // =====================================================================
    // RUTINAS DE CADA USUARIO
    // Por ahora los dos tienen la misma. Para personalizar, reemplazá
    // rutinaBase() por una lista propia, con el mismo formato.
    // segRep: segundos de cada repetición a velocidad normal.
    // =====================================================================
    function rutinaBase() {
        return [
            {
                nombre: 'abdominales', series: 3, reps: 10, segRep: 3,
                explicacion: 'Acostate boca arriba, con las rodillas flexionadas y los pies apoyados en el piso. ' +
                             'Manos detrás de la cabeza, sin tirar del cuello. Subí despacio contrayendo el abdomen y bajá controlando.'
            },
            {
                nombre: 'sentadillas', series: 2, reps: 10, segRep: 3,
                explicacion: 'Parate con los pies separados al ancho de los hombros. ' +
                             'Bajá como si fueras a sentarte en una silla, con la espalda recta y las rodillas sin pasar la punta de los pies. Después subí.'
            },
            {
                nombre: 'rotaciones de tronco', series: 2, reps: 20, segRep: 2,
                explicacion: 'De pie, con los pies firmes y las rodillas apenas flexionadas. ' +
                             'Brazos doblados a la altura del pecho. Girá el tronco hacia un lado y hacia el otro, sin mover la cadera.'
            }
        ]
    }
    property var rutinas: ({
        'Ricardo': rutinaBase(),
        'Natalia': rutinaBase()
    })
    property int segDescanso: 30

    // ---------- Velocidad ----------
    property var nombresVel: ['Lento', 'Normal', 'Rápido']
    property var factoresVel: [1.5, 1.0, 0.7]     // multiplica los tiempos de cada repetición
    property var ratesVel: [-0.25, 0.0, 0.25]     // velocidad de la voz
    property int velocidad: 1
    onVelocidadChanged: {
        if (tts) { try { tts.rate = ratesVel[velocidad] } catch (e) { } }
        guardar()
    }

    // ---------- Usuario y progreso ----------
    property string usuario: ''
    property var rutina: usuario === '' ? [] : rutinas[usuario]
    property var listaSeries: armarLista(rutina)
    property int totalSeries: listaSeries.length
    property int hechas: 0              // series completadas
    property int serieActual: -1        // índice en listaSeries de la serie en curso
    property int serieGuardada: 0       // desde dónde retomar si se cierra la app
    property int porcentaje: totalSeries > 0 ? Math.round(100 * hechas / totalSeries) : 0

    Settings {
        id: cfg
        category: 'rutinas'
        property string datos: '{}'     // { "Ricardo": {velocidad, serie}, "Natalia": {...} }
    }

    function leerDatos() {
        try { return JSON.parse(cfg.datos) } catch (e) { return {} }
    }
    function guardar() {
        if (usuario === '') return
        let d = leerDatos()
        d[usuario] = { velocidad: velocidad, serie: serieGuardada }
        cfg.datos = JSON.stringify(d)
    }

    function armarLista(r) {
        let l = []
        for (let i = 0; i < r.length; i++) {
            for (let s = 1; s <= r[i].series; s++) {
                let nom = r[i].nombre.charAt(0).toUpperCase() + r[i].nombre.slice(1)
                l.push({ ej: i, s: s, n: r[i].series,
                         etiqueta: nom + ', serie ' + s + ' de ' + r[i].series })
            }
        }
        return l
    }

    // ---------- Estado de la clase ----------
    property var pasos: []
    property int pasoActual: -1
    property bool enMarcha: false
    property bool pausado: false
    property string titulo: ''
    property string mensaje: ''

    // ---------- Voz ----------
    property var tts: null
    property string pendiente: ''
    property bool esperandoVoz: false
    property bool vozEmpezo: false

    Component.onCompleted: {
        crearTts()
        hablar('Hola. ¿Quién va a hacer gimnasia? ¿Ricardo o Natalia?')
    }

    function crearTts() {
        try {
            tts = Qt.createQmlObject('import QtTextToSpeech; TextToSpeech { }', app, 'tts')
            try { tts.locale = Qt.locale('es_AR') } catch (e) { }
            try { tts.rate = ratesVel[velocidad] } catch (e) { }
            tts.stateChanged.connect(alCambiarVoz)
        } catch (e) {
            tts = null
            mensaje = 'Falta el módulo Qt TextToSpeech en Runik.'
            console.log('rutinas: ' + e)
        }
    }

    // Estados de TextToSpeech: 0 Ready, 1 Speaking, 2 Paused, 3 Error, 4 Synthesizing
    function alCambiarVoz() {
        if (!tts) return
        if (tts.state === 0 && pendiente !== '') {
            let t = pendiente
            pendiente = ''
            vozEmpezo = false
            tts.say(t)
            return
        }
        if (tts.state === 1) vozEmpezo = true
        if (tts.state === 0 && esperandoVoz && vozEmpezo) {
            esperandoVoz = false
            programarSiguiente()
        }
        if (tts.state === 3 && esperandoVoz) {
            esperandoVoz = false
            timerVoz.stop()
            tmr.interval = estimarMs(pasos[pasoActual].decir) + esperaDe(pasos[pasoActual])
            tmr.start()
        }
    }

    function estimarMs(t) { return Math.max(800, t.length * 70 * factoresVel[velocidad]) }
    function esperaDe(p) { return p.fijo ? p.espera : Math.round(p.espera * factoresVel[velocidad]) }

    // Habla sin avanzar la rutina (saludos, avisos de pausa)
    function hablar(t) {
        if (!tts) return
        if (tts.state === 0 || tts.state === 1) {
            vozEmpezo = false
            tts.say(t)
        } else {
            pendiente = t
        }
    }

    // Dice un paso de la rutina y, al terminar, programa el siguiente
    function decir(t) {
        esperandoVoz = true
        vozEmpezo = false
        if (!tts || tts.state === 3) {
            esperandoVoz = false
            tmr.interval = estimarMs(t) + esperaDe(pasos[pasoActual])
            tmr.start()
            return
        }
        if (tts.state === 0) tts.say(t)
        else pendiente = t
        timerVoz.interval = estimarMs(t) * 3 + 5000   // por si el motor nunca avisa
        timerVoz.restart()
    }

    function programarSiguiente() {
        timerVoz.stop()
        if (!enMarcha || pausado) return
        tmr.interval = Math.max(1, esperaDe(pasos[pasoActual]))
        tmr.start()
    }

    // ---------- Armado de los pasos ----------
    function numero(n) {
        return ['cero', 'una', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez'][n] || ('' + n)
    }

    // desde: índice en listaSeries. Si desde es 0 y es un comienzo, hace la presentación completa.
    function armarPasos(desde, comienzo) {
        let p = []
        function add(o) { p.push(o) }
        let r = rutina
        let L = listaSeries

        if (comienzo) {
            add({ decir: 'Preparado', espera: 900, titulo: 'Preparado...' })
            add({ decir: 'Listo', espera: 900, titulo: 'Listo...' })
            add({ decir: '¡Ya!', espera: 1200, titulo: '¡Ya!' })
            let partes = []
            for (let i = 0; i < r.length; i++)
                partes.push(numero(r[i].series) + ' series de ' + r[i].reps + ' ' + r[i].nombre)
            let resumen = partes.length > 1
                ? partes.slice(0, -1).join(', ') + ' y ' + partes[partes.length - 1]
                : partes[0]
            add({ decir: 'Vamos, ' + usuario + '. Hoy hacemos ' + resumen + '. Entre serie y serie descansamos ' +
                         segDescanso + ' segundos. Yo te voy contando. ¡Empecemos!',
                  espera: 2000, titulo: 'Rutina de hoy' })
        } else {
            add({ decir: 'Retomamos en ' + L[desde].etiqueta + '.', espera: 1200, titulo: 'Retomamos', fijo: true })
            add({ decir: 'Preparado', espera: 900, titulo: 'Preparado...' })
            add({ decir: 'Listo', espera: 900, titulo: 'Listo...' })
            add({ decir: '¡Ya!', espera: 1200, titulo: '¡Ya!' })
        }

        let ordinales = ['Primer', 'Segundo', 'Tercer', 'Cuarto', 'Quinto', 'Sexto']
        for (let k = desde; k < L.length; k++) {
            let it = L[k]
            let ej = r[it.ej]
            let tit = it.etiqueta
            if (it.s === 1) {
                let nom = ej.nombre.charAt(0).toUpperCase() + ej.nombre.slice(1)
                add({ decir: (ordinales[it.ej] || 'Siguiente') + ' ejercicio: ' + ej.nombre + '. ' + ej.explicacion,
                      espera: 2500, titulo: nom, fijo: true })
            }
            add({ decir: 'Serie ' + it.s + ' de ' + it.n + ' de ' + ej.nombre + '. ¡Vamos!',
                  espera: 1000, titulo: tit, inicioSerie: k })
            for (let rep = 1; rep <= ej.reps; rep++) {
                let txt = '' + rep
                let o = { espera: Math.max(300, ej.segRep * 1000 - 700), titulo: tit + '\n' + rep + ' / ' + ej.reps }
                if (rep === ej.reps - 2 && ej.reps >= 6) txt = rep + ', ¡faltan dos!'
                if (rep === ej.reps) {
                    let pct = Math.round(100 * (k + 1) / L.length)
                    txt = rep + '. ¡Muy bien! Serie terminada. ' +
                          (k + 1 < L.length ? 'Llevamos el ' + pct + ' por ciento de la rutina.' : '¡Completaste el cien por ciento!')
                    o.finSerie = k
                    o.espera = 800
                    o.fijo = true
                }
                o.decir = txt
                add(o)
            }
            if (k + 1 < L.length) {
                add({ decir: 'Descansamos ' + segDescanso + ' segundos. Después sigue ' + L[k + 1].etiqueta + '.',
                      espera: Math.max(1000, (segDescanso - 13) * 1000), titulo: 'Descanso', fijo: true })
                add({ decir: 'Quedan diez segundos. Preparate.', espera: 6000,
                      titulo: 'Descanso\nquedan 10 segundos', fijo: true })
                add({ decir: 'Tres', espera: 600, titulo: 'Descanso\n3', fijo: true })
                add({ decir: 'Dos', espera: 600, titulo: 'Descanso\n2', fijo: true })
                add({ decir: 'Uno', espera: 600, titulo: 'Descanso\n1', fijo: true })
            }
        }
        add({ decir: '¡Terminamos, ' + usuario + '! Excelente trabajo. Tomá un poco de agua y estirá suavemente.',
              espera: 500, titulo: '¡Terminamos!', fijo: true })
        return p
    }

    // ---------- Control ----------
    function elegirUsuario(nombre) {
        usuario = nombre
        let d = leerDatos()[nombre] || {}
        // primero la serie: al cambiar la velocidad se guarda todo
        serieGuardada = (d.serie > 0 && d.serie < totalSeries) ? d.serie : 0
        velocidad = (d.velocidad >= 0 && d.velocidad <= 2) ? d.velocidad : 1
        hechas = serieGuardada
        serieActual = -1
        if (serieGuardada > 0) {
            titulo = 'Hola, ' + nombre
            mensaje = 'La última vez quedaste en ' + listaSeries[serieGuardada].etiqueta +
                      '. Tocá Play para seguir desde ahí, o elegí una serie de la lista.'
        } else {
            titulo = 'Hola, ' + nombre
            mensaje = 'Tocá Play cuando estés listo.'
        }
        hablar(titulo + '. ' + mensaje)
    }

    function cambiarUsuario() {
        detener()
        usuario = ''
        hablar('¿Quién va a hacer gimnasia? ¿Ricardo o Natalia?')
    }

    function arrancarEn(k, comienzo) {
        tmr.stop()
        timerVoz.stop()
        pendiente = ''
        esperandoVoz = false
        if (tts) tts.stop()
        pasos = armarPasos(k, comienzo)
        pasoActual = -1
        hechas = k
        serieActual = k
        serieGuardada = k
        guardar()
        enMarcha = true
        pausado = false
        siguiente('')
    }

    function play() {
        if (!enMarcha) {
            arrancarEn(serieGuardada, serieGuardada === 0)
        } else if (pausado) {
            pausado = false
            pasoActual--                 // repetimos el paso en el que se pausó
            siguiente('Seguimos. ')
        } else {
            pausado = true
            tmr.stop()
            timerVoz.stop()
            pendiente = ''
            esperandoVoz = false
            guardar()
            mensaje = 'En pausa. Tocá Seguir cuando vuelvas.'
            hablar('Pausa. Tocá seguir cuando vuelvas.')
        }
    }

    function retomarEn(k) {
        if (k < 0 || k >= totalSeries) return
        arrancarEn(k, false)
    }

    function detener() {
        enMarcha = false
        pausado = false
        tmr.stop()
        timerVoz.stop()
        pendiente = ''
        esperandoVoz = false
        if (tts) tts.stop()
    }

    function siguiente(prefijo) {
        if (!enMarcha || pausado) return
        pasoActual++
        if (pasoActual >= pasos.length) {
            enMarcha = false
            serieActual = -1
            serieGuardada = 0           // la próxima vez arranca de cero
            guardar()
            mensaje = 'Rutina terminada. ¡Muy bien!'
            return
        }
        let p = pasos[pasoActual]
        if (p.inicioSerie !== undefined) {
            serieActual = p.inicioSerie
            serieGuardada = p.inicioSerie
            guardar()
        }
        if (p.finSerie !== undefined) {
            hechas = p.finSerie + 1
            serieGuardada = hechas < totalSeries ? hechas : 0
            guardar()
        }
        titulo = p.titulo
        mensaje = p.decir
        decir((prefijo || '') + p.decir)
    }

    Timer { id: tmr; repeat: false; onTriggered: app.siguiente('') }
    Timer {
        id: timerVoz
        repeat: false
        onTriggered: {
            if (app.esperandoVoz) {
                app.esperandoVoz = false
                app.pendiente = ''
                app.programarSiguiente()
            }
        }
    }

    // ---------- Componentes ----------
    component BotonGrande: Button {
        id: b
        property bool marcado: false
        property real tam: app.fs
        Accessible.name: text
        contentItem: Text {
            text: b.text
            color: b.marcado ? 'black' : 'white'
            font.pixelSize: b.tam
            font.bold: true
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            color: b.marcado ? 'white' : (b.pressed ? '#333333' : 'black')
            border.color: 'white'
            border.width: 3
            radius: app.fs * 0.3
        }
    }

    // ---------- Pantalla principal ----------
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: app.fs * 0.4
        spacing: app.fs * 0.3
        visible: app.usuario !== ''

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: 'Rutinas · ' + app.usuario
                color: 'white'
                font.pixelSize: app.fs * 1.1
                font.bold: true
                elide: Text.ElideRight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            BotonGrande {
                text: 'Usuario'
                tam: app.fs * 0.7
                Layout.preferredHeight: app.fs * 1.6
                onClicked: app.cambiarUsuario()
            }
        }

        // Texto de lo que se está diciendo
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: app.height * 0.25
            color: 'black'
            border.color: 'white'
            border.width: 3
            radius: app.fs * 0.2
            Flickable {
                anchors.fill: parent
                anchors.margins: app.fs * 0.3
                anchors.rightMargin: app.fs * 0.3
                contentHeight: colTexto.height
                clip: true
                Column {
                    id: colTexto
                    width: parent.width
                    spacing: app.fs * 0.3
                    Text {
                        width: parent.width
                        text: app.titulo
                        color: 'white'
                        font.pixelSize: app.fs * 1.2
                        font.bold: true
                        wrapMode: Text.WordWrap
                        Accessible.name: text
                    }
                    Text {
                        width: parent.width
                        text: app.mensaje
                        color: 'white'
                        font.pixelSize: app.fs * 0.8
                        font.bold: true
                        wrapMode: Text.WordWrap
                        Accessible.name: text
                    }
                }
            }
        }

        // Lista de series: tocar una para retomar desde ahí
        ListView {
            id: lista
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: app.fs * 0.15
            model: app.listaSeries
            currentIndex: app.serieActual
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Rectangle {
                id: item
                width: lista.width - app.fs * 3.6     // deja lugar al círculo verde
                height: app.fs * 1.6
                property bool actual: index === app.serieActual && app.enMarcha
                property bool hecha: index < app.hechas
                color: actual ? 'white' : 'black'
                border.color: 'white'
                border.width: 2
                radius: app.fs * 0.2
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: app.fs * 0.3
                    verticalAlignment: Text.AlignVCenter
                    text: (item.hecha ? '✓ ' : (index + 1) + '. ') + modelData.etiqueta
                    color: item.actual ? 'black' : 'white'
                    font.pixelSize: app.fs * 0.75
                    font.bold: true
                    elide: Text.ElideRight
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: app.retomarEn(index)
                }
                Accessible.role: Accessible.Button
                Accessible.name: modelData.etiqueta + (item.hecha ? ', hecha' : '') + '. Tocá para retomar acá.'
                Accessible.onPressAction: app.retomarEn(index)
            }
        }

        // Velocidad
        RowLayout {
            Layout.fillWidth: true
            spacing: app.fs * 0.2
            Repeater {
                model: 3
                BotonGrande {
                    Layout.fillWidth: true
                    Layout.preferredHeight: app.fs * 1.8
                    tam: app.fs * 0.8
                    text: app.nombresVel[index]
                    marcado: app.velocidad === index
                    Accessible.name: 'Velocidad ' + text + (marcado ? ', elegida' : '')
                    onClicked: {
                        app.velocidad = index
                        app.hablar('Velocidad ' + app.nombresVel[index])
                    }
                }
            }
        }

        BotonGrande {
            Layout.fillWidth: true
            Layout.preferredHeight: app.fs * 2.4
            tam: app.fs * 1.2
            text: !app.enMarcha ? 'Play' : (app.pausado ? 'Seguir' : 'Pausa')
            onClicked: app.play()
        }
    }

    // Círculo verde de avance, a la derecha a media altura
    Rectangle {
        visible: app.usuario !== ''
        width: app.fs * 3.2
        height: width
        radius: width / 2
        color: '#00c853'
        border.color: 'white'
        border.width: 3
        anchors.right: parent.right
        anchors.rightMargin: app.fs * 0.3
        anchors.verticalCenter: parent.verticalCenter
        z: 10
        Text {
            anchors.centerIn: parent
            text: app.porcentaje + '%'
            color: 'black'
            font.pixelSize: parent.width * 0.32
            font.bold: true
        }
        Accessible.role: Accessible.StaticText
        Accessible.name: 'Avance ' + app.porcentaje + ' por ciento'
    }

    // ---------- Pantalla de elección de usuario ----------
    Rectangle {
        anchors.fill: parent
        color: 'black'
        visible: app.usuario === ''
        z: 20
        Column {
            anchors.centerIn: parent
            width: parent.width * 0.85
            spacing: app.fs
            Text {
                width: parent.width
                text: '¿Quién va a hacer gimnasia?'
                color: 'white'
                font.pixelSize: app.fs * 1.3
                font.bold: true
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            BotonGrande {
                width: parent.width
                height: app.fs * 2.6
                tam: app.fs * 1.3
                text: 'Ricardo'
                onClicked: app.elegirUsuario('Ricardo')
            }
            BotonGrande {
                width: parent.width
                height: app.fs * 2.6
                tam: app.fs * 1.3
                text: 'Natalia'
                onClicked: app.elegirUsuario('Natalia')
            }
            Text {
                width: parent.width
                text: app.tts === null ? 'Falta el módulo Qt TextToSpeech en Runik.' : ''
                visible: text !== ''
                color: 'white'
                font.pixelSize: app.fs * 0.7
                font.bold: true
                wrapMode: Text.WordWrap
            }
        }
    }
}
