# Endpoint Health Check (PowerShell)

Herramienta de diagnóstico automatizado para soporte IT (*Help Desk* / *Desktop Support*) diseñada para realizar el *triage* inicial de equipos con Windows 10/11 ante reportes de lentitud, falta de espacio o fallos de conectividad.

## Qué verifica este script

* **Almacenamiento (`C:`):** calcula el espacio libre disponible y lo compara contra un umbral mínimo configurable.
* **Memoria RAM:** evalúa el porcentaje de uso actual frente al límite definido.
* **Servicios críticos:** verifica el estado y tipo de inicio de servicios definidos en `config/thresholds.json`.
* **Conectividad de red:** ejecuta pruebas ICMP (`ping`) hacia destinos externos configurables.
* **Resolución DNS:** comprueba la resolución de nombres (`Resolve-DnsName`) para dominios configurados y registra direcciones IP o errores.
* **Códigos de salida y trazabilidad:** genera un `.log` y un `.json` por ejecución, devolviendo código `0` si todo está `OK` o `1` si hay advertencias (`WARN`).

## Estructura del proyecto

```text
endpoint-health-check/
├── README.md
├── .gitignore
├── config/
│   └── thresholds.json
├── docs/
│   └── triage-runbook.md
├── examples/
│   └── sample-report.json
└── src/
    └── Invoke-EndpointHealthCheck.ps1
```

## Requisitos

* Windows 10 / Windows 11 o Windows Server 2016+.
* PowerShell 5.1 o PowerShell 7+.
* Permisos estándar de usuario (no requiere elevación de administrador para las consultas de solo lectura incluidas).

## Uso

1. Clona o descarga este repositorio.
2. Ajusta los umbrales y servicios a monitorear en `config/thresholds.json` si es necesario.
3. Abre una terminal de PowerShell en la raíz del proyecto y ejecuta:

```powershell
.\src\Invoke-EndpointHealthCheck.ps1
```

### Parámetros opcionales

Puedes especificar una ruta distinta para el archivo de configuración o para la carpeta donde se guardarán los reportes:

```powershell
.\src\Invoke-EndpointHealthCheck.ps1 -ConfigPath ".\config\thresholds.json" -OutputDirectory ".\reports"
```

> **Nota:** Si la política de ejecución de scripts está restringida en tu equipo, puedes ejecutarlo en la sesión actual con:
> `powershell -ExecutionPolicy Bypass -File .\src\Invoke-EndpointHealthCheck.ps1`

## Documentación operativa

Consulta [`docs/triage-runbook.md`](docs/triage-runbook.md) para ver los pasos de verificación, mitigación y escalamiento ante cada alerta, y [`examples/sample-report.json`](examples/sample-report.json) para revisar un ejemplo de salida JSON.
