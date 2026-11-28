#!/bin/bash
# Copia del manual de gbpublisher a la aplicación — gbManual
# ============================================================================
# El manual es un libro más, l-AYUDA, que se genera con gbpublisher (SC-112).
# Su salida HTML queda en docs/ de este proyecto: index.html y assets/ (css,
# js y las figuras en assets/media/). Este script la copia a .hidden/manual/
# del proyecto gbpublisher, que entra entera al .deb y se instala en
# /usr/share/gbpublisher/manual/. Solo el HTML: el EPUB y el PDF no viajan.
#
# USO
#   ./copiar-manual.sh [--simular] [destino]
#
#   --simular  muestra lo que cambiaría, sin copiar ni borrar nada
#   destino    la carpeta .hidden/manual/ de gbpublisher. Opcional: sin él,
#              ~/05_Proyectos/gbPublisher/.hidden/manual
#
# QUÉ HACE
#   - Copia solo lo nuevo o modificado. Compara por contenido (--checksum):
#     cada generación reescribe todos los archivos y cambia sus fechas, así
#     que comparar por fecha copiaría siempre todo.
#   - Borra del destino lo que ya no está en docs/ (--delete). Sin el
#     borrado, una página o una figura que salió del manual seguiría
#     viajando en el .deb.
#   - No copia nada si docs/index.html no existe o está vacío: con --delete,
#     una salida a medio generar vaciaría el manual de la aplicación.
#
# CÓDIGOS DE SALIDA
#   0 copiado (o simulado), o sin cambios
#   1 no se copió nada
# ============================================================================

set -euo pipefail

# --- 1. MENSAJES (LOS MISMOS COLORES QUE LA CONSOLA DE gbpublisher) ---
if [[ -t 1 ]]; then
    C_PASO=$'\e[1;34m'; C_OK=$'\e[32m'; C_AVISO=$'\e[33m'; C_ERROR=$'\e[1;31m'; C_FIN=$'\e[0m'
else
    C_PASO=""; C_OK=""; C_AVISO=""; C_ERROR=""; C_FIN=""
fi
paso()  { printf '\n%s== %s ==%s\n' "$C_PASO" "$1" "$C_FIN"; }
ok()    { printf '  %s✓%s %s\n' "$C_OK" "$C_FIN" "$1"; }
aviso() { printf '  %s!%s %s\n' "$C_AVISO" "$C_FIN" "$1"; }
morir() { printf '  %s✗ %s%s\n' "$C_ERROR" "$1" "$C_FIN" >&2; exit 1; }

# --- 2. ARGUMENTOS ---
SIMULAR=0
DESTINO=""
for arg in "$@"; do
    case "$arg" in
        --simular) SIMULAR=1 ;;
        -h|--help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*)        morir "Opción desconocida: $arg (ver --help)" ;;
        *)         [[ -z "$DESTINO" ]] || morir "Sobra un argumento: $arg"
                   DESTINO="$arg" ;;
    esac
done

# EL ORIGEN ES SIEMPRE docs/ DE ESTE PROYECTO, SE LLAME DESDE DONDE SE LLAME
DIR_PROYECTO="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
ORIGEN="$DIR_PROYECTO/docs"
DESTINO="${DESTINO:-$HOME/05_Proyectos/gbPublisher/.hidden/manual}"
DESTINO="${DESTINO%/}"

# --- 3. VERIFICACIONES ---
paso "Verificaciones"

command -v rsync >/dev/null 2>&1 || morir "Falta rsync (sudo apt install rsync)"
ok "rsync $(rsync --version | head -n1 | awk '{print $3}')"

[[ -f "$DIR_PROYECTO/l-AYUDA.md" ]] ||
    morir "No está l-AYUDA.md en $DIR_PROYECTO: este no es el proyecto del manual"
ok "Proyecto: $DIR_PROYECTO"

# SIN index.html NO HAY MANUAL: --delete DEJARÍA LA APLICACIÓN SIN NADA
[[ -s "$ORIGEN/index.html" ]] ||
    morir "No hay docs/index.html: generá primero el HTML del libro"
ok "Salida: $ORIGEN"

# EL DESTINO TIENE QUE ESTAR DENTRO DE UN PROYECTO gbpublisher: .hidden/ CON engine/
DIR_HIDDEN="$(dirname "$DESTINO")"
[[ "$(basename "$DESTINO")" == "manual" && "$(basename "$DIR_HIDDEN")" == ".hidden" && -d "$DIR_HIDDEN/engine" ]] ||
    morir "El destino no es .hidden/manual de un proyecto gbpublisher: $DESTINO"
mkdir -p "$DESTINO" || morir "No se pudo crear $DESTINO"
ok "Destino: $DESTINO"

# --- 4. COPIA ---
if (( SIMULAR )); then
    paso "Simulación: lo que cambiaría"
else
    paso "Copiando"
fi

OPCIONES=(--recursive --links --times --checksum --delete --itemize-changes)
(( SIMULAR )) && OPCIONES+=(--dry-run)

# LA BARRA FINAL DEL ORIGEN COPIA EL CONTENIDO DE docs/, NO LA CARPETA
CAMBIOS="$(rsync "${OPCIONES[@]}" "$ORIGEN/" "$DESTINO/")" ||
    morir "rsync terminó con error: el destino puede haber quedado a medio copiar"

# --- 5. INFORME ---
# --itemize-changes: «>f» ARCHIVO COPIADO (NUEVO SI SIGUE «+++++++++»),
# «*deleting» BORRADO, «cd» CARPETA CREADA
NUEVOS=0; MODIFICADOS=0; BORRADOS=0
while IFS= read -r linea; do
    [[ -z "$linea" ]] && continue
    case "$linea" in
        '*deleting '*) BORRADOS=$((BORRADOS + 1))
                       nombre="${linea#\*deleting}"
                       printf '    - %s\n' "${nombre#"${nombre%%[![:space:]]*}"}" ;;
        '>f+++++++++ '*) NUEVOS=$((NUEVOS + 1));      printf '    + %s\n' "${linea#* }" ;;
        '>f'*)         MODIFICADOS=$((MODIFICADOS + 1)); printf '    ~ %s\n' "${linea#* }" ;;
    esac
done <<< "$CAMBIOS"

if (( NUEVOS + MODIFICADOS + BORRADOS == 0 )); then
    ok "Sin cambios: .hidden/manual/ ya es igual a docs/"
elif (( SIMULAR )); then
    aviso "Se copiarían $NUEVOS nuevos y $MODIFICADOS modificados, y se borrarían $BORRADOS (nada se tocó)"
else
    ok "$NUEVOS nuevos, $MODIFICADOS modificados, $BORRADOS borrados"
    aviso "Queda armar el .deb de gbpublisher para que el manual nuevo viaje"
fi

exit 0
