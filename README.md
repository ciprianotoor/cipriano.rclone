# Rclone para Omarchy

Plugin de barra para Omarchy que muestra el estado de un montaje `rclone`, las transferencias activas y la actividad reciente de archivos. Incluye accesos rápidos a la interfaz web de rclone y a la carpeta montada.

## Características

- Estado del servicio `rclone-onedrive.service`.
- Transferencias activas consultadas mediante la API RC de rclone.
- Actividad local y remota: archivos creados, modificados o eliminados.
- Lista las últimas 50 actividades; los archivos existentes se abren al hacer clic.
- Menú **Configurar** para elegir el remoto, guardar la carpeta local de bisync sin iniciarlo y seleccionar aplicaciones para `.doc`, `.docx`, `.xls`, `.xlsx`, `.ppt` y `.pptx`.
- Las asociaciones de archivos solo cambian cuando se elige una aplicación en el menú.
- La configuración de bisync se guarda en `~/.config/rclone.activity/bisync.json`; no modifica `rclone.conf`, crea carpetas ni inicia sincronización.
- Notificaciones de escritorio para cambios detectados.
- Rutas locales bajo `~/OneDrive`.
- Clic en una actividad reciente para abrir el archivo; las eliminaciones no se abren.
- Interfaz web abierta con `rclone gui`.
- Colores y estados adaptados al tema actual de Omarchy.

## Requisitos

- Omarchy Linux con Omarchy Shell.
- `rclone` instalado.
- Un remoto configurado, por ejemplo `onedrive`.
- `fuse3` para `rclone mount`.
- `inotify-tools` para detectar cambios locales (`inotifywait`).
- `systemd --user` y `notify-send`.
- `python3`, `gio` y `xdg-utils` para consultar y cambiar asociaciones de archivos.

Comprueba las dependencias:

```bash
command -v rclone inotifywait notify-send systemctl python3 gio xdg-mime
rclone listremotes
```

## Instalación

### 1. Instalar el plugin

```bash
mkdir -p ~/.config/omarchy/plugins/rclone.activity
cp BarWidget.qml Panel.qml manifest.json ~/.config/omarchy/plugins/rclone.activity/
cp -r scripts systemd ~/.config/omarchy/plugins/rclone.activity/
```

Añade `rclone.activity` a la sección `bar.layout.right` de `~/.config/omarchy/shell.json`.

### 2. Instalar el servicio de montaje

Edita `systemd/rclone-onedrive.service` si tu remoto o punto de montaje son diferentes. Después:

```bash
mkdir -p ~/.config/systemd/user ~/.local/bin
cp systemd/rclone-onedrive.service ~/.config/systemd/user/
cp systemd/rclone-activity.service ~/.config/systemd/user/
cp systemd/rclone-remote-activity.service ~/.config/systemd/user/
cp scripts/rclone-activity-watch.sh ~/.local/bin/
cp scripts/rclone-remote-activity-watch.sh ~/.local/bin/
cp scripts/rclone-latest-activity.sh ~/.local/bin/
chmod +x ~/.local/bin/rclone-*-watch.sh
systemctl --user daemon-reload
systemctl --user enable --now rclone-onedrive.service
systemctl --user enable --now rclone-activity.service
systemctl --user enable --now rclone-remote-activity.service
```

### 3. Recargar Omarchy

```bash
omarchy restart shell
```

## Configuración

Por defecto usa:

```text
Remoto:       onedrive:
Montaje:       ~/OneDrive
API RC:       http://127.0.0.1:5572
Registro:     ~/.local/state/rclone/activity.log
```

Para usar otra nube, configura el remoto con `rclone config` y cambia `onedrive:` en el servicio. El botón **Interfaz web** abre la consola de rclone, donde puedes añadir y autorizar otros remotos.

## Configuración asistida con Codex

Copia este prompt en Codex para configurar el plugin de forma interactiva:

```text
Configura este plugin de rclone para Omarchy conmigo. Lee el README y revisa
el estado actual antes de cambiar nada. Hazme preguntas y espera mis respuestas:

1. ¿Qué remoto de rclone debo usar? Comprueba los nombres con `rclone listremotes`;
   el valor predeterminado es `onedrive:`.
2. ¿Mantengo el punto de montaje `~/OneDrive`?
3. ¿Quieres que añada `rclone.activity` a la barra derecha?
4. ¿Quieres que instale y habilite los servicios de usuario para que arranquen
   automáticamente?

No me pidas contraseñas ni tokens. No leas, muestres ni copies
`~/.config/rclone/rclone.conf`. Si falta el remoto, guíame para crearlo y
autorizarlo con `rclone config` en mi equipo.

Antes de editar configuraciones, copiar archivos, instalar dependencias o
habilitar/iniciar servicios, explícame los cambios y pide mi confirmación.
Si elijo un remoto o punto de montaje distinto, actualiza todas las referencias
relacionadas en servicios, scripts y plugin. Mantén la API RC en
`127.0.0.1`; no la expongas a la red. Al terminar, comprueba los servicios y
el montaje e informa claramente de cualquier error.
```

## Uso

- Clic izquierdo en el icono: abre actividad; clic derecho: abre directamente **Ajustes**.
- El botón **Configurar** está junto a **Interfaz web**, **Abrir carpeta** y actualizar.
- Clic central: actualiza la información.
- **Interfaz web**: abre la administración web con `rclone gui`.
- **Abrir carpeta**: abre `~/OneDrive`.
- **Configurar**: permite elegir el remoto y guardar la ruta local de bisync, además de elegir la aplicación predeterminada de cada formato Office. Bisync permanece pausado: no se copian datos ni se excluyen carpetas. `~/OneDrive` es un montaje FUSE y no debe usarse como carpeta local de bisync hasta resolver el montaje.
- **Última actividad**: abre la ruta del último archivo detectado.

La detección remota se consulta cada 5 segundos y el panel refresca su actividad cada segundo. Las transferencias rápidas pueden no permanecer visibles en la cola, pero los cambios detectados se guardan en el registro y generan una notificación.

## Diagnóstico

```bash
systemctl --user status rclone-onedrive.service
systemctl --user status rclone-activity.service
systemctl --user status rclone-remote-activity.service
findmnt ~/OneDrive
tail -f ~/.local/state/rclone/activity.log
```

Si el montaje queda desconectado, reinicia el servicio:

```bash
systemctl --user restart rclone-onedrive.service
```

## Estructura

```text
rclone.activity/
├── BarWidget.qml
├── Panel.qml
├── manifest.json
├── scripts/
│   ├── rclone-activity-watch.sh
│   ├── rclone-bisync-config.py
│   ├── rclone-mime-apps.py
│   └── rclone-remote-activity-watch.sh
└── systemd/
    ├── rclone-onedrive.service
    ├── rclone-activity.service
    └── rclone-remote-activity.service
```

## Seguridad

La API RC escucha solo en `127.0.0.1` y se usa sin autenticación porque no se expone a la red. No publiques tu `rclone.conf`, tokens ni credenciales.

## Licencia

MIT.
