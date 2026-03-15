--Practica de DataWarehouse

select *
from flights;

-- Enunciado 1
-- Cuántos registros hay en total

select 
	count(*) as Registros_totales
from flights;

-- Cuántos registros distintos hay

select
	count(flight_row_id) as cantidad_vuelos,
	count(distinct unique_identifier) as cant_dist_vuelos
from flights;

-- Cuántos vuelos tienen más de un registro
select
	unique_identifier,
	count(flight_row_id) as cant_de_vuelos
from flights
group by unique_identifier
having count(flight_row_id) > 1;

-- Enunciado 2
select 
	flight_row_id,
	unique_identifier,
	local_departure,
	local_actual_departure,
	local_arrival,
	local_actual_arrival,
	delay_mins,
	arrival_status,
	created_at,
	updated_at
from flights;

--Respueta: Se crea un nuevo registro a partir del despegue oficial del vuelo, dependiendo de la hora de llegada
-- el arrival status se actualiza en on time (OT) o DY (Delay) si llega justo antes de la hora pre establecida
-- El delay mins será negativo, si llega con retraso, entonces la duplicidad de los registros se debe a que el sistema
-- no sobreescribe la i nformación, sino, genera una nueva fila cada vez que hay una actualización en el vuelo.

-- Enunciado 3 
--Parte 1. El created_at informa cuando un campo ha entrado en la base de datos, cuando existen registros duplicados 
--para un mismo registro (unique_id)
-- el created_at siempre es el mismo y el updated_at es el único que va a ser diferente

select
    unique_identifier, 
    count(distinct created_at) as distintos_created_at
from flights
group by unique_identifier
having count(distinct created_at) > 1;

--Parte 2. Enunciado 3
-- No pueden haber fechas de updated_at antes del ingreso por primera vez de los registros a la base de datos,
-- representados por created_at, hacemos la prueba
-- con la siguiente query y vemos que no hay ninguna fila que cumpla la condición proporcionada
select *
from flights
where updated_at < created_at;

--Enunciado 4. CTE Que será utilizado para los siguientes enunciados
-- CTE para obtener la fecha de la última actualización por cada identificador único
with info_ultimo_vuelo as (
	select
		unique_identifier,
		max(updated_at) as ultimo_registro_vuelo
	from flights
	group by unique_identifier
)
-- Seleccionamos el vuelo más reciente de cada registro mediante un JOIN
select base.*
from flights as base
join info_ultimo_vuelo as inf 
  on base.unique_identifier = inf.unique_identifier 
  and base.updated_at = inf.ultimo_registro_vuelo;

--Enunciado 5. Utilizamos la CTE del enunciado 4
with info_ultimo_vuelo as (
	select
		unique_identifier,
		max(updated_at) as ultimo_registro_vuelo
	from flights
	group by unique_identifier
),
--H
info_vuelo_clean as (
    select
        base.*,
        -- local_departure. En caso de que local_actual_departure sea NULL, colocamos el valor de base.local_departure de ese registro
        -- en caso de que sea null base.local_departure colcoamos el valor del registro de base.created_at que sería el momento 
        --en el que se crea el registro en la base de datos
       	coalesce(base.local_departure, base.created_at) as effective_local_departure,
        coalesce(base.local_actual_departure, base.local_departure, base.created_at) as actual_departure_reconstructed,
        -- local_arrival (parte extra)
        -- En caso de que base.local_actual_arrival sea null, le asignamos el valor de base.local_arrival para ese registro 
        coalesce(base.local_arrival, base.created_at) as effective_local_arrival,
		coalesce(base.local_actual_arrival, base.local_arrival) as effective_local_actual_arrival
    from flights as base
    join info_ultimo_vuelo as inf 
      on base.unique_identifier = inf.unique_identifier 
      and base.updated_at = inf.ultimo_registro_vuelo
)

select *
from info_vuelo_clean;

--Enunciado 6
-- Utilizamos la CTE creada en el enunciado 4
with info_ultimo_vuelo as (
	select
		unique_identifier,
		max(updated_at) as ultimo_registro_vuelo
	from flights
	group by unique_identifier
), 
info_vuelos_updated as
(
	select base.*
	from flights as base
	join info_ultimo_vuelo as inf 
	  on base.unique_identifier = inf.unique_identifier 
	  and base.updated_at = inf.ultimo_registro_vuelo
)
-- Cuántos tipos de vuelo existen y cuántos vuelos hay por cada estado, mediante un count, contamos cuántos tipos de status_type 
--existen por status_arrival
select 
	arrival_status,
	count(arrival_status) as status_type
from info_vuelos_updated
group by arrival_status;

-- Se han identificado tres categorías principales que sirve como base para el resto del estudio de los siguientes enunciados:
--OT (On Time): Serían los vuelos que cumplieron con su itinerario programado
--DY (Delayed) Vuelos que presentaron desviaciones temporales en su salida
--CX (Cancelled) Operaciones que fueron suspendidas

----------------------
select *
from airports;
--Enunciado 7
-- Utilizamos el CTE del enunciado 4
with info_ultimo_vuelo as (
	select
		unique_identifier,
		max(updated_at) as ultimo_registro_vuelo
	from flights
	group by unique_identifier
),
vuelos_limpios as (
    select base.*
    from flights as base
    join info_ultimo_vuelo as inf 
      on base.unique_identifier = inf.unique_identifier 
      and base.updated_at = inf.ultimo_registro_vuelo
)
-- De qué país despegan, cuántos por país
select 
    air.country,              
    count(*) as total_vuelos  
from vuelos_limpios as vl
join airports as air           
  on vl.departure_airport = air.airport_code 
group by air.country
order by total_vuelos desc;
-- Según los valores proporcionados por la query, España es con difernecia el país con mayor volumen de operaciones en el dataset, 
--registrand un total de 118 vuelos. Seguido de Francia con 26, Estados Unidos con 25, Paises Bajos con 17 y Reino Unido con 16. 
--Podría sugerir que el análisis de retrasos y estados de vuelo tienen un mayor peso y representatividad en el caso de España


----------------
-- Enunciado 8:
with info_ultimo_vuelo as (
    select
        unique_identifier,
        max(updated_at) as ultimo_registro_vuelo
    from flights
    group by unique_identifier
),
vuelos_deduplicados as (
    select base.*
    from flights as base
    join info_ultimo_vuelo as inf 
      on base.unique_identifier = inf.unique_identifier 
      and base.updated_at = inf.ultimo_registro_vuelo
),
vuelos_con_delay as (
    select 
        v.arrival_status, -- aquí cambiamos status por 'arrival_status'
        a.country,
        extract(epoch from (
            coalesce(v.local_actual_departure, v.local_departure, v.created_at) - 
            coalesce(v.local_departure, v.created_at)
        )) / 60 as delay_minutos
    from vuelos_deduplicados v
    join airports a on v.departure_airport = a.airport_code
)
select 
    country,
    arrival_status as estado_vuelo,
    round(avg(delay_minutos), 2) as delay_medio,
    count(*) as total_vuelos
from vuelos_con_delay
group by country, arrival_status
order by country, delay_medio desc;
-- España y Estados Unidos presentan los mayores problemas de puntualidad. Siendo de estos, Estados Unidos quien lidera 
--el retraso medio con 25 minutos por vueloo demorado, siguiéndole España con 21.21 . Francia y Reino Unido se mantienten 
--en un rango intermedio, y terminaría siendo Netherlands el destacado de esta categoría con un retraso medio de 7.22 minutos

-----------------
-- Enunciado 9:
with info_ultimo_vuelo as (
    select
        unique_identifier,
        max(updated_at) as ultimo_registro_vuelo
    from flights
    group by unique_identifier
),
vuelos_deduplicados as (
    select base.*
    from flights as base
    join info_ultimo_vuelo as inf 
      on base.unique_identifier = inf.unique_identifier 
      and base.updated_at = inf.ultimo_registro_vuelo
),
vuelos_con_estaciones as (
    select 
        v.arrival_status,
        a.country,
        -- extraemos el mes para categorizar la estación
        case 
            when extract(month from v.local_departure) in (12, 1, 2) then 'invierno'
            when extract(month from v.local_departure) in (3, 4, 5) then 'primavera'
            when extract(month from v.local_departure) in (6, 7, 8) then 'verano'
            when extract(month from v.local_departure) in (9, 10, 11) then 'otoño'
        end as estacion,
        -- cálculo del delay en minutos
        extract(epoch from (
            coalesce(v.local_actual_departure, v.local_departure, v.created_at) - 
            coalesce(v.local_departure, v.created_at)
        )) / 60 as delay_minutos
    from vuelos_deduplicados v
    join airports a on v.departure_airport = a.airport_code
)
select 
    country,
    estacion,
    arrival_status as estado_vuelo,
    round(avg(delay_minutos), 2) as delay_medio,
    count(*) as total_vuelos
from vuelos_con_estaciones
group by country, estacion, arrival_status
order by country, delay_medio desc;
------ Lo mostrado en la tabla, sería otoño la estación del año que impacta más en el delay medio en el país. 
--Resultando un 23.13 para españa
-- y un valor de 18.33 para Francia
-- también la primavera impacta más en el delay como se observa con un valor de 22.35 para España

-----------------------------
--Enunciado 10:
with actualizaciones_por_vuelo as (
    select 
        unique_identifier,
        departure_airport,
        count(*) as cantidad_actualizaciones -- Cuántos snapshots tiene cada vuelo
    from flights
    group by unique_identifier, departure_airport
)
select 
    departure_airport,
    round(avg(cantidad_actualizaciones), 2) as frecuencia_media
from actualizaciones_por_vuelo
group by departure_airport
order by frecuencia_media desc;

-- Hong Kong, Dublin y London city. tienen una media superior de 23 actualizaciones por vuelo lo que podría significar un 
--monitoreo detallado y de manera constante, se puede afirmar que es de alta calidad para estas ubicaciones, 
--los aeropuertos de Barcelona, Nueva York, y Ezeiza muestran según la tabla resultante, frecuencias cercanas a 3 actualizaciones