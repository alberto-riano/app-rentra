# Rentra

App de iPhone para pequeños propietarios en España: lleva los inmuebles y sus inquilinos, qué renta paga cada uno y qué día, quién ha pagado este mes y quién no, los gastos de cada inmueble con la foto del ticket y un resumen anual de ingresos y gastos como base para la declaración de la renta. SwiftUI, SwiftData y Swift Charts, sin dependencias externas. Los datos se guardan solo en el iPhone.

Es la primera versión (MVP) de la plataforma descrita en «Plataforma integral de gestión de alquileres».

## Instalar en el iPhone

1. Abre `Rentra.xcodeproj` en Xcode.
2. En el target **Rentra > Signing & Capabilities**, comprueba el equipo de desarrollador.
3. Conecta el iPhone, selecciónalo como destino y pulsa **Run**. Requiere iOS 18 o posterior.

O por TestFlight, sin cable:

```bash
./testflight.sh
```

Compila, firma y sube la app. La primera vez hay que crear la app en App Store Connect con el identificador `com.albertoriano.rentra` y añadirse a un grupo de pruebas internas (el certificado **Apple Distribution** es el mismo que el de Gastos). El equipo se puede cambiar con `TEAM_ID=XXXX ./testflight.sh`. Cada versión de TestFlight caduca a los 90 días.

## Cómo funciona

- **Cobros**: las mensualidades del mes, separadas en Con retraso, Pendientes, Pagados en parte y Cobrados, con lo esperado, lo cobrado y lo que falta. Arriba aparecen los atrasos de meses anteriores. Deslizando a la derecha se marca como cobrada; tocándola se apunta un pago parcial, la fecha o una nota. Con las flechas se cambia de mes.
- **Inmuebles**: cada inmueble con su tipo, dirección, porcentaje de titularidad, inquilinos actuales y anteriores, las cifras del año y sus últimos gastos.
- **Inquilinos**: renta, día de cobro (del 1 al 28), entrada, salida y fianza. Al dar de alta a alguien que ya llevaba tiempo, los meses anteriores se dan por cobrados. Si cambia la renta, se actualizan las mensualidades sin cobrar desde ese mes.
- **Gastos**: importe, fecha, inmueble, categoría fiscal, concepto, si es **fijo o variable** y foto del ticket o factura (cámara o Fotos). La foto se reduce a 2000 px y se guarda fuera de la base de datos. Cada categoría trae su tipo por defecto (comunidad, IBI, seguros, suministros o intereses son fijos; reparaciones, agencia o abogados, variables) y se puede cambiar en cada gasto.
- **Gastos periódicos**: al apuntar un gasto se puede marcar que se repite (mensual, bimestral, trimestral, semestral o anual), o crearlo en Gastos > Gastos periódicos con su primer pago. Cada vez que toca se apunta solo como un gasto normal, que luego se puede cambiar o borrar (lo borrado no vuelve). Cambiar el importe o la frecuencia vale para los próximos; también se puede dejar de repetir.
- **Resumen > Resultados (PyG)**: la cuenta de resultados del año, de todos los inmuebles o de cada uno: ingresos por alquiler, gastos fijos y variables por categoría, resultado de explotación, intereses de la hipoteca como gasto financiero y resultado antes de impuestos con su margen. Las mejoras van aparte como inversión. Se puede compartir como texto.
- **Resumen > Renta**: por año e inmueble, ingresos íntegros, gastos por categoría, el límite de intereses y reparaciones (no pueden superar los ingresos; el exceso pasa a los cuatro años siguientes), la amortización del inmueble (3 % de la base: el mayor entre el coste de compra que corresponde a la construcción y su valor catastral, por los meses alquilados) y de las mejoras de años anteriores, las mejoras del año aparte porque se amortizan desde el siguiente, y el rendimiento neto estimado. El coste de compra y el valor catastral se rellenan en la ficha del inmueble. Avisa de los gastos sin ticket y se puede compartir como texto.
- **Avisos**: en Ajustes se activan. El día de cobro avisa de que toca cobrar y, si sigue sin marcarse, vuelve a avisar unos días después. Se reprograman al abrir la app y al cambiar un cobro.

Las mensualidades se crean solas cada mes desde la entrada del inquilino hasta su salida. Los tipos de inmueble y las categorías se guardan como texto, así que se pueden añadir sin migrar la base de datos.

El resumen fiscal es una **estimación**: no incluye la amortización del inmueble ni del mobiliario, las reducciones por alquiler de vivienda ni la imputación de rentas de los días vacío.

## Probar con datos de ejemplo

En **Ajustes > Datos de ejemplo** se cargan tres inmuebles (un piso con hipoteca, un ático por habitaciones a medias y una plaza de garaje) con sus inquilinos, cobros de los últimos meses (alguno con retraso y otro pagado en parte) y gastos típicos de este año y el anterior, varios con foto de ticket. No envían avisos. El mismo botón los borra después, con sus inquilinos, cobros y gastos, sin tocar lo que hayas añadido tú.

En Debug también se puede lanzar la app con el argumento `-muestras` (Xcode > Product > Scheme > Edit Scheme > Run > Arguments) arranca con tres inmuebles de ejemplo en memoria, sin tocar tus datos.

## Icono

```bash
swift Design/make-icon.swift Rentra/Assets.xcassets/AppIcon.appiconset/icon.png
```

## Tests

```bash
xcodebuild test -project Rentra.xcodeproj -scheme Rentra -destination 'platform=iOS Simulator,name=iPhone 17'
```
