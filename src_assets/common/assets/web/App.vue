<script setup lang="ts">
import { onMounted } from 'vue';
import { useI18n } from 'vue-i18n';

import AppShell from '@/components/layout/AppShell.vue';
import AuthView from '@/views/AuthView.vue';
import { useSystemStore } from '@/stores/system';

const system = useSystemStore();
const baseUrl = import.meta.env.BASE_URL;
const { t } = useI18n();

onMounted(() => {
  void system.initialize();
});
</script>

<template>
  <div v-if="system.booting" class="boot-screen" role="status" aria-live="polite">
    <svg width="45" height="45" viewBox="0 0 36 36" fill="none" aria-hidden="true">
      <circle cx="18" cy="18" r="16" stroke="#F59E0B" stroke-width="2.5" opacity="0.35" />
      <circle cx="18" cy="18" r="9.5" fill="url(#solaris-boot-grad)" />
      <defs>
        <linearGradient id="solaris-boot-grad" x1="8" y1="8" x2="28" y2="28" gradientUnits="userSpaceOnUse">
          <stop stop-color="#FBBF24" />
          <stop offset="1" stop-color="#D97706" />
        </linearGradient>
      </defs>
    </svg>
    <div>
      <strong>Solaris</strong>
      <span>{{ t('ui.app.connecting') }}</span>
    </div>
  </div>

  <AuthView v-else-if="system.needsSetup || system.needsLogin" />

  <AppShell v-else>
    <RouterView />
  </AppShell>

  <div class="visually-hidden" aria-live="polite" aria-atomic="true">
    {{ system.error ? t(system.error) : '' }}
  </div>
</template>
