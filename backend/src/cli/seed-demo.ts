import { pathToFileURL } from 'node:url';
import { and, eq } from 'drizzle-orm';
import { closeDb, createDb, type Db } from '../db/client.js';
import {
  bookings,
  businesses,
  services,
  users,
  workingHours,
  type BookingStatus,
} from '../db/schema.js';
import { addDays, addisDayStart, addisToday, addisWeekday } from '../lib/clock-time.js';
import { newReference } from '../modules/bookings/booking.service.js';
import { etbToSantim } from '../lib/money.js';

interface DemoProvider {
  phone: string;
  owner: string;
  name: string;
  slug: string;
  categoryId: string;
  location: string;
  description: string;
  services: [name: string, durationMins: number, priceETB: number][];
}

/** Sample providers so testers and app reviewers see a full app. Never used in production. */
const DEMO: DemoProvider[] = [
  {
    phone: '+251911000001',
    owner: 'Abebe Kebede',
    name: 'Bole Barber Studio',
    slug: 'demo-bole-barber-studio',
    categoryId: 'barber',
    location: 'Bole, Addis Ababa',
    description: 'Clean fades and beard trims near Edna Mall.',
    services: [
      ['Haircut', 30, 150],
      ['Skin Fade', 45, 250],
      ['Beard Trim', 15, 80],
    ],
  },
  {
    phone: '+251911000002',
    owner: 'Selam Tesfaye',
    name: 'Selam Beauty Lounge',
    slug: 'demo-selam-beauty-lounge',
    categoryId: 'beauty',
    location: 'Kazanchis, Addis Ababa',
    description: 'Braids, hair styling and makeup for every occasion.',
    services: [
      ['Braids', 120, 600],
      ['Hair Styling', 60, 350],
      ['Makeup', 45, 500],
    ],
  },
  {
    phone: '+251911000003',
    owner: 'Dawit Alemu',
    name: 'Piassa Classic Cuts',
    slug: 'demo-piassa-classic-cuts',
    categoryId: 'barber',
    location: 'Piassa, Addis Ababa',
    description: 'A neighbourhood barber since 2010.',
    services: [
      ['Haircut', 30, 100],
      ['Kids Haircut', 20, 70],
    ],
  },
  {
    phone: '+251911000004',
    owner: 'Hana Girma',
    name: 'Bole Fit Gym',
    slug: 'demo-bole-fit-gym',
    categoryId: 'fitness',
    location: 'Bole, Addis Ababa',
    description: 'Personal training and group classes.',
    services: [
      ['Personal Training', 60, 600],
      ['Group Class', 45, 200],
    ],
  },
  {
    phone: '+251911000005',
    owner: 'Dr. Meron Haile',
    name: 'Kazanchis Family Clinic',
    slug: 'demo-kazanchis-family-clinic',
    categoryId: 'medical',
    location: 'Kazanchis, Addis Ababa',
    description: 'General check-ups and consultations.',
    services: [
      ['General Consultation', 30, 400],
      ['Blood Pressure Check', 15, 100],
    ],
  },
  {
    phone: '+251911000006',
    owner: 'Yonas Bekele',
    name: 'Sarbet Car Care',
    slug: 'demo-sarbet-car-care',
    categoryId: 'auto',
    location: 'Sarbet, Addis Ababa',
    description: 'Car wash, detailing and oil changes.',
    services: [
      ['Car Wash', 45, 300],
      ['Oil Change', 30, 900],
      ['Full Detailing', 180, 2500],
    ],
  },
];

const DEMO_CUSTOMER = { phone: '+251911000010', name: 'Demo Customer' };

/** Bookings for the demo customer: [provider slug, service, open-day index, Addis "HH:mm", status, guest]. */
const DEMO_BOOKINGS: [string, string, number, string, BookingStatus, string | null][] = [
  ['demo-bole-barber-studio', 'Haircut', 0, '10:00', 'CONFIRMED', null],
  ['demo-selam-beauty-lounge', 'Braids', 1, '15:00', 'PENDING', null],
  ['demo-piassa-classic-cuts', 'Haircut', 0, '11:00', 'CONFIRMED', 'Almaz'],
];

/** The next `count` days after today that demo businesses open (Monday to Saturday). */
function nextOpenDays(now: Date, count: number): string[] {
  const days: string[] = [];
  for (let d = addDays(addisToday(now), 1); days.length < count; d = addDays(d, 1)) {
    if (addisWeekday(d) !== 0) days.push(d);
  }
  return days;
}

/** A demo customer with a few upcoming bookings, added once. Returns how many were added. */
async function seedDemoBookings(db: Db, now: Date): Promise<number> {
  return db.transaction(async (tx) => {
    const [customer] = await tx
      .insert(users)
      .values({ ...DEMO_CUSTOMER, role: 'CUSTOMER' })
      .onConflictDoUpdate({ target: users.phone, set: { name: DEMO_CUSTOMER.name } })
      .returning();
    if (!customer) throw new Error('demo customer insert failed');
    const [already] = await tx.select().from(bookings).where(eq(bookings.customerId, customer.id));
    if (already) return 0;

    const openDays = nextOpenDays(now, 2);
    let added = 0;
    for (const [slug, serviceName, dayIndex, hhmm, status, guestName] of DEMO_BOOKINGS) {
      const [row] = await tx
        .select({ business: businesses, service: services })
        .from(businesses)
        .innerJoin(services, eq(services.businessId, businesses.id))
        .where(and(eq(businesses.slug, slug), eq(services.name, serviceName)));
      const day = openDays[dayIndex];
      if (!row || !day) continue;
      const [h = 0, m = 0] = hhmm.split(':').map(Number);
      const startsAt = new Date(addisDayStart(day).getTime() + (h * 60 + m) * 60_000);
      await tx.insert(bookings).values({
        reference: newReference(),
        customerId: customer.id,
        businessId: row.business.id,
        serviceId: row.service.id,
        startsAt,
        endsAt: new Date(startsAt.getTime() + row.service.durationMins * 60_000),
        status,
        priceSantim: row.service.priceSantim,
        durationMins: row.service.durationMins,
        guestName,
        guestPhone: guestName ? '+251911000011' : null,
      });
      added += 1;
    }
    return added;
  });
}

/** Creates the demo providers that don't exist yet, and the demo customer's bookings. Safe to run again. */
export async function seedDemo(
  db: Db,
  opts: { env: string; now?: Date },
): Promise<{ created: number; bookings: number }> {
  if (opts.env === 'production') throw new Error('Demo data is never added in production.');
  let created = 0;
  for (const demo of DEMO) {
    const added = await db.transaction(async (tx) => {
      const [existing] = await tx.select().from(businesses).where(eq(businesses.slug, demo.slug));
      if (existing) return false;
      const [owner] = await tx
        .insert(users)
        .values({ phone: demo.phone, name: demo.owner, role: 'PROVIDER' })
        .onConflictDoUpdate({ target: users.phone, set: { role: 'PROVIDER' } })
        .returning();
      if (!owner) throw new Error('demo owner insert failed');
      const [business] = await tx
        .insert(businesses)
        .values({
          ownerId: owner.id,
          slug: demo.slug,
          name: demo.name,
          categoryId: demo.categoryId,
          phone: demo.phone,
          location: demo.location,
          description: demo.description,
          openTime: 8,
          closeTime: 19,
          instantBooking: true,
        })
        .returning();
      if (!business) throw new Error('demo business insert failed');
      await tx.insert(services).values(
        demo.services.map(([name, durationMins, priceETB]) => ({
          businessId: business.id,
          name,
          durationMins,
          priceSantim: etbToSantim(priceETB),
        })),
      );
      await tx.insert(workingHours).values(
        [1, 2, 3, 4, 5, 6].map((dayOfWeek) => ({
          businessId: business.id,
          dayOfWeek,
          openMin: 8 * 60,
          closeMin: 19 * 60,
          breakStartMin: 13 * 60,
          breakEndMin: 14 * 60,
        })),
      );
      return true;
    });
    if (added) created += 1;
  }
  return { created, bookings: await seedDemoBookings(db, opts.now ?? new Date()) };
}

// pnpm db:seed-demo
const invokedDirectly = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) {
  const url = process.env.DATABASE_URL;
  if (!url) {
    console.error('Usage: DATABASE_URL=… pnpm db:seed-demo');
    process.exit(1);
  }
  const db = createDb(url, { max: 1 });
  seedDemo(db, { env: process.env.NODE_ENV ?? 'development' })
    .then(({ created, bookings: added }) => {
      console.log(
        `Demo providers added: ${String(created)}, demo bookings added: ${String(added)}`,
      );
    })
    .catch((err: unknown) => {
      console.error(err instanceof Error ? err.message : err);
      process.exitCode = 1;
    })
    .finally(() => closeDb(db));
}
