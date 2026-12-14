import { and, asc, eq, isNull } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { services, type Business, type Service } from '../../db/schema.js';
import { notFound } from '../../lib/errors.js';
import { etbToSantim, santimToEtb } from '../../lib/money.js';
import { isUuid } from '../../lib/uuid.js';
import type { MyServiceResponse, ServiceInput, UpdateServiceBody } from './schemas.js';

export function toMyService(s: Service): MyServiceResponse {
  return {
    id: s.id,
    name: s.name,
    description: s.description,
    durationMins: s.durationMins,
    priceETB: santimToEtb(s.priceSantim),
    isActive: s.isActive,
    isPremium: s.isPremium,
    included: s.isPremium ? s.included : [],
    atHome: s.atHome,
  };
}

const serviceNotFound = () => notFound('Service not found');

/** A provider's own services. Deleting is soft, so past bookings keep the service's name. */
export class ServicesService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async list(business: Business): Promise<MyServiceResponse[]> {
    const rows = await this.deps.db
      .select()
      .from(services)
      .where(and(eq(services.businessId, business.id), isNull(services.deletedAt)))
      .orderBy(asc(services.createdAt), asc(services.id));
    return rows.map(toMyService);
  }

  async create(business: Business, body: ServiceInput): Promise<MyServiceResponse> {
    const now = this.now();
    const [row] = await this.deps.db
      .insert(services)
      .values({
        businessId: business.id,
        name: body.name,
        description: body.description === '' ? null : (body.description ?? null),
        durationMins: body.durationMins,
        priceSantim: etbToSantim(body.priceETB),
        isActive: body.isActive ?? true,
        isPremium: body.isPremium ?? false,
        atHome: body.atHome ?? false,
        included: body.included ?? [],
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    if (!row) throw new Error('service insert failed');
    return toMyService(row);
  }

  async update(
    business: Business,
    id: string,
    body: UpdateServiceBody,
  ): Promise<MyServiceResponse> {
    const changes: Partial<typeof services.$inferInsert> = {
      ...(body.name !== undefined && { name: body.name }),
      ...(body.description !== undefined && {
        description: body.description === '' ? null : body.description,
      }),
      ...(body.durationMins !== undefined && { durationMins: body.durationMins }),
      ...(body.priceETB !== undefined && { priceSantim: etbToSantim(body.priceETB) }),
      ...(body.isActive !== undefined && { isActive: body.isActive }),
      ...(body.isPremium !== undefined && { isPremium: body.isPremium }),
      ...(body.atHome !== undefined && { atHome: body.atHome }),
      ...(body.included !== undefined && { included: body.included }),
    };
    const [row] = await this.deps.db
      .update(services)
      .set({ ...changes, updatedAt: this.now() })
      .where(this.ownLiveService(business, id))
      .returning();
    if (!row) throw serviceNotFound();
    return toMyService(row);
  }

  async remove(business: Business, id: string): Promise<void> {
    const now = this.now();
    const [row] = await this.deps.db
      .update(services)
      .set({ deletedAt: now, isActive: false, updatedAt: now })
      .where(this.ownLiveService(business, id))
      .returning({ id: services.id });
    if (!row) throw serviceNotFound();
  }

  private ownLiveService(business: Business, id: string) {
    if (!isUuid(id)) throw serviceNotFound();
    return and(
      eq(services.id, id),
      eq(services.businessId, business.id),
      isNull(services.deletedAt),
    );
  }
}
