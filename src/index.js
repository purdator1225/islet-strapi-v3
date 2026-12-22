'use strict';

// Read-only content types the public website fetches at build time.
// Granting `find` here means a fresh database (or a new deploy) doesn't need
// the permission ticked by hand in Settings → Roles → Public.
const PUBLIC_READ_ACTIONS = [
  'api::supper-club.supper-club.find',
  'api::supper-club-event.supper-club-event.find',
];

module.exports = {
  /**
   * An asynchronous register function that runs before
   * your application is initialized.
   *
   * This gives you an opportunity to extend code.
   */
  register(/*{ strapi }*/) {},

  /**
   * An asynchronous bootstrap function that runs before
   * your application gets started.
   *
   * This gives you an opportunity to set up your data model,
   * run jobs, or perform some special logic.
   */
  async bootstrap({ strapi }) {
    const publicRole = await strapi.db
      .query('plugin::users-permissions.role')
      .findOne({ where: { type: 'public' } });
    if (!publicRole) return;

    for (const action of PUBLIC_READ_ACTIONS) {
      const existing = await strapi.db
        .query('plugin::users-permissions.permission')
        .findOne({ where: { action, role: publicRole.id } });
      if (!existing) {
        await strapi.db
          .query('plugin::users-permissions.permission')
          .create({ data: { action, role: publicRole.id } });
        strapi.log.info(`[bootstrap] Granted public permission: ${action}`);
      }
    }
  },
};
