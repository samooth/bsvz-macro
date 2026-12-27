[English](FAQ.md) · **Español**

# bsvz-macro
---
## FAQ

### 1. ¿Qué problema resuelve?
**El problema:** Bitcoin Script nativo es un lenguaje de bajo nivel basado en pila. Carece de comodidades de programación modernas como bucles, variables o funciones reutilizables. Escribir contratos inteligentes complejos, covenants o lógica de tokens en Bitcoin Script puro es muy verboso, propenso a errores y difícil de auditar. Un solo error en la manipulación de la pila puede provocar transacciones fallidas o contratos explotados.

**La solución:** `bsvz-macro` es un **compilador de expansión de macros de costo cero**. Permite a los desarrolladores escribir macros de alto nivel y parametrizadas (p. ej., bucles, lógica condicional o plantillas complejas de contratos) en un formato legible. En tiempo de compilación (en la wallet), estas macros se "desenrollan" en opcodes planos, deterministas y estándar de Bitcoin Script. 
*Crucialmente, el nodo de Bitcoin nunca ve la macro*; solo ve bytecode estándar compatible con el consenso. Esto ofrece a los desarrolladores la ergonomía de un lenguaje de alto nivel sin sacrificar la seguridad y la compatibilidad de Bitcoin Script nativo.

---

### 2. Cómo ayuda esto a tu negocio

#### ⏱️ **Ahorra tiempo (desarrollo acelerado)**
* **Plantillas de protocolo preconstruidas:** La biblioteca incluye más de 51 macros registradas para estándares BSV establecidos, listas para usar. En lugar de pasar semanas haciendo ingeniería inversa o codificando manualmente la lógica de pila para protocolos de tokens, puedes invocar al instante macros como `BSV20_MINT`, `BOLT_SMB_LOCK_SUFFIX` (para tokens de capa 1), `INSCRIPTION` (para Ordinals/NFTs) o `PUSHTX` (para introspección de transacciones/covenants).
* **Desenrollado de bucles y compilación condicional:** Los desarrolladores pueden escribir `LOOP[5]{ OP_<i> OP_ADD }` una sola vez, y el compilador lo expande de forma segura. Esto elimina horas de codificación manual repetitiva y depuración.
* **Salida al mercado más rápida:** Al abstraer la manipulación de pila de bajo nivel, tu equipo de ingeniería puede centrarse en la lógica de negocio y las funcionalidades del producto en lugar de en las peculiaridades de los opcodes de blockchain.

#### 💰 **Reduce costos (comisiones optimizadas y mitigación de riesgos)**
* **Comisiones de transacción más bajas:** En BSV, las comisiones de transacción se basan en el tamaño en bytes. El compilador de macros garantiza una salida "idéntica bit a bit" a un Script escrito a mano y altamente optimizado. Evita que los desarrolladores escriban por accidente código inflado e ineficiente que costaría más en comisiones de red.
* **Seguridad "fail-fast" en tiempo de compilación:** La herramienta incluye un *simulador simbólico de pila* y *validación de límites*. Simula cómo se comportará la pila y aplica límites de consenso/política *antes* de que el código se transmita a la red. Esto evita transacciones fallidas costosas, comisiones desperdiciadas y vulnerabilidades costosas en contratos inteligentes.
* **Cero sobrecarga en tiempo de ejecución:** Como toda la expansión ocurre en tiempo de compilación (incluso en `comptime` en Zig), no se añade absolutamente ninguna sobrecarga computacional ni latencia a tu wallet o servicios de backend.

#### 📈 **Genera ingresos (habilita aplicaciones avanzadas que generan ingresos)**
* **Desbloquea contratos inteligentes complejos:** Al hacer factible la escritura de covenants y lógica avanzada, tu negocio puede construir aplicaciones descentralizadas (dApps) sofisticadas en BSV que antes eran demasiado arriesgadas o caras de desarrollar.
* **Lanza economías de tokens:** Con macros integradas y auditadas para **BOLT** (el protocolo de tokens nativo de capa 1 de BSV), **BSV-20** y **BSV-21**, tu negocio puede desplegar rápidamente tokens fungibles, NFTs o programas de fidelización con reglas de covenant integradas y seguras.
* **Nuevos modelos de negocio de datos y NFT:** El soporte nativo para macros `MAP`, `BCAT`, `Ordinals` y `Sigil NFT` permite a tu negocio construir fácilmente aplicaciones en torno al almacenamiento descentralizado de datos, la inscripción de metadatos y la propiedad digital, abriendo nuevas fuentes de monetización.

---

### 3. Ventajas técnicas clave para tu equipo de ingeniería
* **Lenguaje y ecosistema:** Escrito en **Zig**, un lenguaje de sistemas moderno, de alto rendimiento y seguro en memoria. Se integra directamente con `bsvz` (la biblioteca fundamental de BSV para Zig) y `zig-wallet-toolbox`.
* **Soporte para WebAssembly (WASM):** El compilador central se compila a un módulo WASM pequeño (~70 KB) y sin dependencias. Esto significa que puedes ejecutar este compilador de macros de forma segura *del lado del cliente* en un navegador web o una wallet móvil, garantizando que las claves privadas nunca salgan del dispositivo del usuario.
* **Enfoque estricto en BSV:** La herramienta está diseñada explícitamente para la red BSV (soportando sus límites de script más grandes y opcodes específicos) y tiene licencia Open BSV License, garantizando la alineación con el ecosistema BSV.

### Recomendación resumida
Si tu negocio está construyendo wallets, contratos inteligentes, plataformas de tokens o aplicaciones de datos en **Bitcoin SV**, `bsvz-macro` es un multiplicador de fuerza. Reducirá significativamente tus costos de desarrollo y auditoría, minimizará el riesgo de errores costosos on-chain y permitirá a tu equipo desplegar protocolos BSV complejos que generan ingresos en una fracción del tiempo que llevaría usar Bitcoin Script puro.
