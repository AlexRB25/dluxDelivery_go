import type { Cambio, Lugar, Punto, Viaje } from "./types";

// Cómo se ve cada estado del viaje. Los estados los ponen el reparto (dispatch_tick) y el conductor (advance_trip);
// la app solo los lee con my_trip.

/** Minutos que el conductor espera gratis al recogerte (pickup_free_wait_min de la base). */
export const ESPERA_GRATIS_MIN = 5;

export type Estado = "agendado" | "buscando" | "en_camino" | "llego" | "en_viaje" | "terminado" | "cancelado";

export type Progreso = {
  estado: Estado;
  titulo: string;
  texto: string;
  avance: number;
  conductor: Punto | null;
  /** Minutos que faltan para que llegue el conductor o para llegar al destino. */
  faltan: number | null;
  /** Minutos que lleva el conductor esperando en el origen. */
  espera: number;
  ruta: Lugar[];
  pendientes: Cambio[];
  km: number;
};

export function progreso(v: Viaje, ahora: number): Progreso {
  const x = v.seguimiento;
  const ruta = [v.origen, ...v.paradas, v.destino];
  const pendientes: Cambio[] = x.cambios
    .filter((c) => c.status === "pending")
    .map((c) => ({ id: c.id, tipo: c.kind === "add_stop" ? "parada" : "destino", lugar: { id: c.id, nombre: c.address, direccion: c.address, ubicacion: { lat: 0, lng: 0 } }, pedido: Date.parse(c.created_at) }));
  const base = { ruta, pendientes, km: v.km, espera: 0, conductor: null as Punto | null, faltan: null as number | null };
  // la lista (my_trips) no trae al conductor: hasta abrir el viaje se dice "Tu conductor"
  const nombre = x.hayConductor ? v.conductor.nombre.split(" ")[0] : "Tu conductor";
  const paquete = v.tipo === "parcel";
  switch (x.estado) {
    case "canceled":
      return { ...base, estado: "cancelado", titulo: "Viaje cancelado", texto: "", avance: 0 };
    case "scheduled": {
      const h = v.programado ? new Date(v.programado).toLocaleString("es-MX", { weekday: "long", day: "numeric", hour: "2-digit", minute: "2-digit" }) : "";
      return { ...base, estado: "agendado", titulo: "Viaje agendado", texto: `Te recogemos el ${h}. Buscamos conductor antes de la hora.`, avance: 0.03 };
    }
    case "searching":
      return { ...base, estado: "buscando", titulo: "Buscando conductor…", texto: `Le avisamos a los conductores de ${v.servicio.nombre} más cercanos.`, avance: 0.08 };
    case "assigned":
    case "arriving":
      if (x.llego) {
        return {
          ...base,
          estado: "llego",
          titulo: paquete ? `${nombre} llegó por el paquete` : `${nombre} llegó`,
          texto: paquete ? "Entrégale el paquete." : !x.hayConductor ? "" : `Busca el ${v.conductor.vehiculo} ${v.conductor.color.toLowerCase()} con placas ${v.conductor.placas}.`,
          avance: 0.32,
          conductor: x.conductorPos,
          espera: x.llegoEn ? Math.max(0, Math.floor((ahora - x.llegoEn) / 60000)) : 0,
        };
      }
      return {
        ...base,
        estado: "en_camino",
        titulo: `${nombre} va por ${paquete ? "el paquete" : "ti"}`,
        texto: x.hayConductor ? [v.conductor.vehiculo, v.conductor.color.toLowerCase(), v.conductor.placas].filter(Boolean).join(" · ") : "",
        avance: 0.2,
        conductor: x.conductorPos,
        faltan: x.eta,
      };
    case "in_progress":
      return {
        ...base,
        estado: "en_viaje",
        titulo: paquete ? "Tu paquete va en camino" : "En camino a tu destino",
        texto: x.eta ? `Llegada aprox. ${new Date(ahora + x.eta * 60000).toLocaleTimeString("es-MX", { hour: "2-digit", minute: "2-digit" })}` : "",
        avance: 0.6,
        conductor: x.conductorPos,
        faltan: x.eta,
      };
    default:
      return { ...base, estado: "terminado", titulo: paquete ? "Paquete entregado" : "Llegaste a tu destino", texto: "Gracias por viajar con Dlux.", avance: 1 };
  }
}

/** Cobro final según la base: paradas, esperas y propina ya incluidas. */
export function cuentaFinal(v: Viaje) {
  return {
    tarifa: v.tarifa + v.seguimiento.extras,
    descuento: v.descuento + v.seguimiento.credito,
    propina: v.propina ?? 0,
    cargoTarjeta: v.cargoTarjeta,
    total: v.total,
    km: v.km,
    minutos: v.minutos,
  };
}

export const activo = (v: Viaje) => !["completed", "canceled"].includes(v.seguimiento.estado);
