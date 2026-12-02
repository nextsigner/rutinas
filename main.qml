import QtQuick
import QtQuick.Controls

Window {
    id: app
    width: Qt.platform.os === 'android' ? 640 : 608
    height: Qt.platform.os === 'android' ? 480 : 1080
    visible: true
    title: "Rutinas"
    color: 'black'

    property bool appRotated: Qt.platform.os === 'android' ? Screen.width > Screen.height : Screen.width < Screen.height
    property int fs: !appRotated ? width * 0.05 : height * 0.05

    // ---------- Rutina ----------
    // segRep: segundos de cada repetición (incluye lo que tarda en decir el número)
    property var rutina: [
        {
            nombre: 'abdominales', singular: 'abdominal', series: 3, reps: 10, segRep: 3,
            explicacion: 'Acostate boca arriba, con las rodillas flexionadas y los pies apoyados en el piso. ' +
                         'Manos detrás de la cabeza, sin tirar del cuello. Subí despacio contrayendo el abdomen y bajá controlando.'
        },
        {
            nombre: 'sentadillas', singular: 'sentadilla', series: 2, reps: 10, segRep: 3,
            explicacion: 'Parate con los pies separados al ancho de los hombros. ' +
                         'Bajá como si fueras a sentarte en una silla, con la espalda recta y las rodillas sin pasar la punta de los pies. Después subí.'
        },
        {
            nombre: 'rotaciones de tronco', singular: 'rotación', series: 2, reps: 20, segRep: 2,
            explicacion: 'De pie, con los pies firmes y las rodillas apenas flexionadas. ' +
                         'Brazos doblados a la altura del pecho. Girá el tronco hacia un lado y hacia el otro, sin mover la cadera.'
        }
    ]
    property int segDescanso: 30

    // ---------- Estado ----------
    property var pasos: []          // cola de pasos {decir, espera(ms), titulo}
    property int pasoActual: -1
    property bool enMarcha: false
    property string titulo: 'Rutina de hoy'
    property string mensaje: 'Tocá Empezar cuando estés listo.'

    // ---------- Voz ----------
    property var tts: null
    property string pendiente: ''       // texto esperando a que el motor esté listo
    property bool esperandoVoz: false   // true mientras se dice el paso actual
    property bool vozEmpezo: false

    Component.onCompleted: crearTts()

    function crearTts() {
        try {
            tts = Qt.createQmlObject('import QtTextToSpeech; TextToSpeech { }', app, 'tts')
            try { tts.locale = Qt.locale('es_AR') } catch (e) { }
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
            // Si la voz falla, seguimos igual calculando un tiempo aproximado
            esperandoVoz = false
            timerVoz.stop()
            tmr.interval = estimarMs(pasos[pasoActual].decir) + pasos[pasoActual].espera
            tmr.start()
        }
    }

    function estimarMs(t) { return Math.max(800, t.length * 70) }

    function decir(t) {
        esperandoVoz = true
        vozEmpezo = false
        if (!tts || tts.state === 3) {
            esperandoVoz = false
            tmr.interval = estimarMs(t) + pasos[pasoActual].espera
            tmr.start()
            return
        }
        if (tts.state === 0) {
            tts.say(t)
        } else {
            pendiente = t      // el motor todavía está arrancando
        }
        // Red de seguridad por si el motor nunca avisa que terminó
        timerVoz.interval = estimarMs(t) * 3 + 5000
        timerVoz.restart()
    }

    function programarSiguiente() {
        timerVoz.stop()
        if (!enMarcha) return
        tmr.interval = Math.max(1, pasos[pasoActual].espera)
        tmr.start()
    }

    // ---------- Armado de la rutina ----------
    function numero(n) {
        return ['cero', 'una', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez'][n] || ('' + n)
    }

    function armarPasos() {
        let p = []
        function add(decir, espera, titulo) { p.push({ decir: decir, espera: espera, titulo: titulo || '' }) }

        add('Preparado', 900, 'Preparado...')
        add('Listo', 900, 'Listo...')
        add('¡Ya!', 1200, '¡Ya!')

        let partes = []
        for (let i = 0; i < rutina.length; i++) {
            let r = rutina[i]
            partes.push(numero(r.series) + ' series de ' + r.reps + ' ' + r.nombre)
        }
        let resumen = partes.slice(0, -1).join(', ') + ' y ' + partes[partes.length - 1]
        add('Hola. Hoy vamos a hacer ' + resumen + '. Entre serie y serie descansamos ' +
            segDescanso + ' segundos. Yo te voy contando. ¡Empecemos!', 2000, 'Rutina de hoy')

        let ordinales = ['Primer', 'Segundo', 'Tercer', 'Cuarto', 'Quinto']
        for (let i = 0; i < rutina.length; i++) {
            let r = rutina[i]
            let tit = r.nombre.charAt(0).toUpperCase() + r.nombre.slice(1)
            add(ordinales[i] + ' ejercicio: ' + r.nombre + '. ' + r.explicacion, 2500, tit)

            for (let s = 1; s <= r.series; s++) {
                let ts = tit + ' · serie ' + s + ' de ' + r.series
                add('Serie ' + s + ' de ' + r.series + '. ¡Vamos!', 1000, ts)
                for (let k = 1; k <= r.reps; k++) {
                    let txt = '' + k
                    if (k === r.reps - 2 && r.reps >= 6) txt = k + ', ¡faltan dos!'
                    if (k === r.reps) txt = k + '. ¡Muy bien!'
                    // la espera ya descuenta más o menos lo que tarda en decir el número
                    add(txt, Math.max(300, r.segRep * 1000 - 700), ts + '\n' + k + ' / ' + r.reps)
                }
                let ultimaSerie = (s === r.series)
                let ultimoEjercicio = (i === rutina.length - 1)
                if (!(ultimaSerie && ultimoEjercicio)) {
                    let sig = ultimaSerie
                        ? 'Ahora sigue: ' + rutina[i + 1].nombre + '.'
                        : 'Después vamos con la serie ' + (s + 1) + '.'
                    add('Descansamos ' + segDescanso + ' segundos. ' + sig,
                        Math.max(1000, (segDescanso - 13) * 1000), 'Descanso')
                    add('Quedan diez segundos. Preparate.', 6000, 'Descanso\nquedan 10 segundos')
                    add('Tres', 600, 'Descanso\n3')
                    add('Dos', 600, 'Descanso\n2')
                    add('Uno', 600, 'Descanso\n1')
                }
            }
        }
        add('¡Terminamos! Excelente trabajo. Tomá un poco de agua y estirá suavemente.', 500, '¡Terminamos!')
        return p
    }

    function empezar() {
        pasos = armarPasos()
        pasoActual = -1
        enMarcha = true
        siguiente()
    }

    function detener() {
        enMarcha = false
        tmr.stop()
        timerVoz.stop()
        pendiente = ''
        esperandoVoz = false
        if (tts) tts.stop()
        titulo = 'Rutina detenida'
        mensaje = 'Tocá Empezar para arrancar de nuevo.'
    }

    function siguiente() {
        if (!enMarcha) return
        pasoActual++
        if (pasoActual >= pasos.length) {
            enMarcha = false
            mensaje = 'Rutina terminada. ¡Muy bien!'
            return
        }
        let p = pasos[pasoActual]
        titulo = p.titulo
        mensaje = p.decir
        decir(p.decir)
    }

    Timer {
        id: tmr
        repeat: false
        onTriggered: app.siguiente()
    }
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

    // ---------- Interfaz ----------
    Column {
        anchors.fill: parent
        anchors.margins: app.fs * 0.5
        spacing: app.fs * 0.5

        Text {
            text: 'Rutinas'
            color: 'white'
            font.pixelSize: app.fs * 1.2
            font.bold: true
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        Rectangle {
            width: parent.width
            height: parent.height - y - btn.height - txtProgreso.height - parent.spacing * 2
            color: 'black'
            border.color: 'white'
            border.width: 3
            radius: app.fs * 0.2

            Flickable {
                anchors.fill: parent
                anchors.margins: app.fs * 0.4
                contentHeight: colTexto.height
                clip: true
                Column {
                    id: colTexto
                    width: parent.width
                    spacing: app.fs * 0.5
                    Text {
                        width: parent.width
                        text: app.titulo
                        color: 'white'
                        font.pixelSize: app.fs * 1.5
                        font.bold: true
                        wrapMode: Text.WordWrap
                        Accessible.name: text
                    }
                    Text {
                        width: parent.width
                        text: app.mensaje
                        color: 'white'
                        font.pixelSize: app.fs
                        font.bold: true
                        wrapMode: Text.WordWrap
                        Accessible.name: text
                    }
                }
            }
        }

        Text {
            id: txtProgreso
            width: parent.width
            color: 'white'
            font.pixelSize: app.fs * 0.7
            font.bold: true
            text: app.enMarcha && app.pasos.length > 0
                  ? 'Progreso: ' + Math.round(100 * (app.pasoActual + 1) / app.pasos.length) + '%'
                  : ''
        }

        Button {
            id: btn
            width: parent.width
            height: app.fs * 2.4
            text: app.enMarcha ? 'Detener' : 'Empezar'
            Accessible.name: text
            onClicked: app.enMarcha ? app.detener() : app.empezar()
            contentItem: Text {
                text: btn.text
                color: 'white'
                font.pixelSize: app.fs * 1.2
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle {
                color: btn.pressed ? '#333333' : 'black'
                border.color: 'white'
                border.width: 4
                radius: app.fs * 0.3
            }
        }
    }
}
