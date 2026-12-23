<script>
import RebasedPromo from 'ee_component/vue_shared/components/rebased_promo/rebased_promo.vue';
import IndexLayout from '~/vue_shared/components/index_layout.vue';
import { markHomepageAppMounted } from '../utils/performance';
import GreetingHeader from './greeting_header.vue';
import ActivityWidget from './activity_widget.vue';
import QuickAccessWidget from './quick_access_widget.vue';
import MergeRequestsWidget from './merge_requests_widget.vue';
import TodosWidget from './todos_widget.vue';
import PickUpWidget from './pick_up_widget.vue';
import UseGitlabLocallyWidget from './use_gitlab_locally_widget.vue';

export default {
  name: 'HomepageApp',
  components: {
    IndexLayout,
    GreetingHeader,
    ActivityWidget,
    TodosWidget,
    QuickAccessWidget,
    MergeRequestsWidget,
    PickUpWidget,
    UseGitlabLocallyWidget,
    RebasedPromo,
  },
  props: {
    activityPath: {
      type: String,
      required: true,
    },
    lastPushEvent: {
      type: Object,
      required: false,
      default: null,
    },
    showUseGitlabLocallyWidget: {
      type: Boolean,
      required: false,
      default: false,
    },
    showRebasedPromo: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    shouldShowPickUpWidget() {
      if (!this.lastPushEvent?.create_mr_path) return false;

      // Show widget if we have a push event and either backend says show OR we have valid data
      return Boolean(this.lastPushEvent.show_widget || this.lastPushEvent.branch_name);
    },
  },
  mounted() {
    markHomepageAppMounted();
  },
};
</script>

<template>
  <index-layout :page-heading-sr-only="true" :heading="__('Home')">
    <main class="homepage-dashboard" data-testid="homepage-dashboard">
      <greeting-header />
      <div class="homepage-dashboard__layout">
        <section
          class="homepage-dashboard__primary gl-flex gl-flex-col gl-gap-6 @md/panel:gl-col-span-2"
          :aria-label="s__('HomePage|Your workspace')"
        >
          <pick-up-widget v-if="shouldShowPickUpWidget" :last-push-event="lastPushEvent" />
          <todos-widget />
          <h2 class="homepage-dashboard__section-title homepage-dashboard__activity-title">
            {{ s__('HomePage|Activity') }}
          </h2>
          <activity-widget :activity-path="activityPath" />
        </section>
        <aside
          class="homepage-dashboard__aside gl-flex gl-flex-col gl-gap-6"
          :aria-label="s__('HomePage|Quick access')"
        >
          <rebased-promo v-if="showRebasedPromo" placement="homepage" />
          <use-gitlab-locally-widget v-if="showUseGitlabLocallyWidget" />
          <merge-requests-widget />
          <h2 class="homepage-dashboard__section-title">{{ s__('HomePage|Quick access') }}</h2>
          <quick-access-widget />
        </aside>
      </div>
    </main>
  </index-layout>
</template>

<style lang="scss" scoped>
.homepage-dashboard {
  --homepage-dashboard-surface: var(--gl-color-surface-container-low, var(--gl-color-neutral-50));
  --homepage-dashboard-outline: var(--gl-color-border-subtle, var(--gl-color-neutral-200));

  &__intro {
    display: flex;
    align-items: flex-end;
    justify-content: space-between;
    gap: var(--gl-spacing-scale-6, 24px);
    margin-bottom: var(--gl-spacing-scale-6, 24px);
    padding: var(--gl-spacing-scale-6, 24px);
    border: 1px solid var(--homepage-dashboard-outline);
    border-radius: var(--gl-border-radius-lg, 16px);
    background: var(--homepage-dashboard-surface);
  }

  &__eyebrow {
    margin: 0 0 var(--gl-spacing-scale-2, 8px);
    color: var(--gl-color-text-subtle);
    font-size: var(--gl-font-size-sm, 12px);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }

  &__title {
    margin: 0;
    color: var(--gl-color-text-default);
    font-size: var(--gl-font-size-4xl, 32px);
    font-weight: 600;
    letter-spacing: -0.02em;
  }

  &__description {
    max-width: 32rem;
    margin: 0;
    color: var(--gl-color-text-subtle);
    font-size: var(--gl-font-size-md, 16px);
    line-height: 1.5;
  }

  &__layout {
    display: grid;
    grid-template-columns: minmax(0, 2fr) minmax(16rem, 1fr);
    gap: var(--gl-spacing-scale-6, 24px);
  }

  &__section-title {
    margin: 0 0 calc(var(--gl-spacing-scale-3, 12px) * -1);
    color: var(--gl-color-text-default);
    font-size: var(--gl-font-size-lg, 18px);
    font-weight: 600;
  }

  &__activity-title {
    margin-top: var(--gl-spacing-scale-6, 24px);
  }

  @media (max-width: 768px) {
    &__intro {
      align-items: flex-start;
      flex-direction: column;
    }

    &__layout {
      grid-template-columns: minmax(0, 1fr);
    }
  }
}
</style>
