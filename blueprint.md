# Blueprint: Rastreador GPS con ESP32 y Flutter

## Visión General

Esta aplicación de Flutter está diseñada para funcionar como un rastreador GPS en tiempo real, conectándose a un dispositivo ESP32 (con nombre BLE "Morty_C3") a través de Bluetooth Low Energy (BLE). La aplicación mostrará la ubicación del rastreador en un mapa y proporcionará información adicional como el nombre del dispositivo y su nivel de batería.

## Diseño y Características

*   **Estilo Visual:** Interfaz limpia y funcional centrada en el mapa. Se utilizarán componentes de Material Design para una experiencia de usuario nativa.
*   **Componentes:**
    *   **Mapa Interactivo:** Usando `flutter_map`, el mapa mostrará la última ubicación conocida del rastreador con un marcador.
    *   **Panel de Información:** Una superposición en la parte inferior de la pantalla mostrará el estado de la conexión, el nombre del rastreador y el nivel de la batería.
    *   **Botón de Escaneo:** Un `FloatingActionButton` permitirá al usuario iniciar el proceso de escaneo y conexión con el ESP32.
*   **Fuentes y Colores:**
    *   **Fuente:** Se utilizará la fuente predeterminada de Material Design (Roboto).
    *   **Paleta de Colores:** Un esquema de colores simple basado en un color primario (Azul) para la AppBar y el botón de acción, con un fondo de mapa estándar.
*   **Navegación:** La aplicación consta de una única pantalla principal.

## Plan de Implementación Actual

1.  **Verificar Dependencias:** Asegurar que `flutter_blue_plus`, `flutter_map`, y `latlong2` estén en `pubspec.yaml`.
2.  **Actualizar `lib/main.dart`:**
    *   Añadir variables de estado para gestionar la conexión BLE, el nombre del rastreador, el nivel de la batería y los resultados del escaneo.
    *   Crear una función `scanAndConnect()` para buscar, encontrar y conectarse al dispositivo ESP32 "Morty_C3".
    *   Implementar la suscripción a la característica BLE para recibir los datos del ESP32.
    *   Modificar la función `_parseData()` para extraer el nombre, la latitud, la longitud y el nivel de batería del string recibido.
    *   Diseñar la interfaz de usuario (UI) para mostrar el estado de la conexión, el nombre del dispositivo y el nivel de batería.
    *   Agregar un `FloatingActionButton` para que el usuario inicie el escaneo.
    *   Gestionar el estado de la conexión y los posibles errores.
3.  **Formatear y Analizar:** Ejecutar las herramientas de formato y análisis de Dart para asegurar la calidad del código.

