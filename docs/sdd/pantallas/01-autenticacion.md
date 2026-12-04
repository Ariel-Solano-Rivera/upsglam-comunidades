# SDD de pantalla — Autenticación

| Campo | Valor |
|---|---|
| Widget | `AuthScreen` |
| Archivo | `lib/screens/auth_screen.dart` |
| Función | Registro e inicio de sesión mediante Supabase Auth; acceso invitado local separado |
| Estado | Parcial: código integrado y acceso invitado implementado; Supabase requiere validación en dispositivo |

Entradas: nombre (registro), correo y contraseña. La contraseña solo se entrega a
Supabase; no se persiste ni registra. `AppServices.authenticate` usa `signUp` o
`signInWithPassword`; una sesión confirmada abre `AppShell`. Cerrar sesión llama
`Supabase.auth.signOut`.

Estados: bienvenida, formulario de ingreso, formulario de registro, enviando, error y
sesión válida. Sin `--dart-define` aparece un modo demostración explícito; nunca se
mezcla silenciosamente con una sesión real.

La bienvenida expone `Ingresar como invitado`. Esta acción activa `guestMode` solo en
memoria y abre `AppShell` con los datos de demostración rotulados. No crea una identidad,
no obtiene JWT ni invoca operaciones protegidas. Solo usa la vista previa GPU si el servidor
activó `GUEST_PREVIEW_ENABLED`. Al cerrar sesión
se desactiva `guestMode`; un reinicio también lo descarta.

Errores visibles: validación local, correo por confirmar, credenciales rechazadas y
fallos de red. Pruebas pendientes: sesión persistente, confirmación de correo, cierre y
token expirado en Android real.

> **Actualización 0.6.0 (2026-12-01), prevalece sobre lo anterior:** no existe modo demostración.
> El invitado es una cuenta anónima real de Supabase y usa las mismas operaciones que cualquiera.

> **Actualización 0.8.0 (2026-12-02), prevalece sobre lo anterior:** se retiró el acceso
> como invitado. La bienvenida ofrece «Crear mi cuenta» y «Ya tengo una cuenta»; solo hay
> sesiones de correo y contraseña de Supabase Auth. `main.dart` escucha
> `onAuthStateChange`: si llega `signedOut` o la sesión ya no puede renovarse, la app vuelve
> a esta pantalla en lugar de seguir con llamadas que fallarían con 401. Validado por API:
> inicio de sesión, `/me` propio y 401 sin JWT o con JWT falso (E2E F-00). Pendiente:
> registro con confirmación de correo en la APK.

> **Actualización 0.9.0 (2026-12-03), prevalece sobre lo anterior:** arriba y al centro
> solo aparece el nombre «UPSGlam» (widget `Wordmark`), como el nombre de Instagram en su
> acceso; se retiraron la marca «UPSGlam Comunidades» y el botón «Ingresar» de la esquina,
> que repetía «Ya tengo una cuenta». En el formulario, «UPSGlam» queda centrado junto al
> botón de volver. Sin compilar ni probar.
