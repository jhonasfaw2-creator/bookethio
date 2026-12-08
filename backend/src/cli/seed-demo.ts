import { pathToFileURL } from 'node:url';
import { eq } from 'drizzle-orm';
import { closeDb, createDb, type Db } from '../db/client.js';
import { businesses, services, users, workingHours } from '../db/schema.js';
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

/** Creates the demo providers that don't exist yet. Safe to run again. */
export async function seedDemo(db: Db, opts: { env: string }): Promise<{ created: number }> {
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
  return { created };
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
    .then(({ created }) => {
      console.log(`Demo providers added: ${String(created)}`);
    })
    .catch((err: unknown) => {
      console.error(err instanceof Error ? err.message : err);
      process.exitCode = 1;
    })
    .finally(() => closeDb(db));
}
