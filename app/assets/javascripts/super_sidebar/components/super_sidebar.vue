<script>
import { computed, defineAsyncComponent } from 'vue';
import { GlAvatar, GlIcon } from '@gitlab/ui';
import { GlBreakpointInstance, breakpoints } from '@gitlab/ui/src/utils'; // eslint-disable-line no-restricted-syntax -- GlBreakpointInstance is used intentionally here. In this case we must obtain viewport breakpoints
import { PortalTarget } from 'portal-vue';
import { Mousetrap } from '~/lib/mousetrap';
import { TAB_KEY_CODE } from '~/lib/utils/keycodes';
import { keysFor, TOGGLE_SUPER_SIDEBAR } from '~/behaviors/shortcuts/keybindings';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { EVENT_OPEN_GLOBAL_SEARCH } from '~/vue_shared/global_search/constants';
import { JS_TOGGLE_EXPAND_CLASS } from '../constants';
import { sidebarState } from '../state';
import {
  isCollapsed,
  toggleSuperSidebarCollapsed,
  toggleSuperSidebarIconOnly,
} from '../super_sidebar_collapsed_state_manager';
import { trackContextAccess } from '../utils';
import { initSpotlightHover } from '../spotlight_hover';
import IconOnlyToggle from './icon_only_toggle.vue';
import ManageOrganizationButton from './manage_organization_button.vue';
import HelpCenter from './help_center.vue';
import SidebarMenu from './sidebar_menu.vue';
import SidebarPreferences from './sidebar_preferences.vue';

export default {
  name: 'SuperSidebar',
  components: {
    GlAvatar,
    GlIcon,
    IconOnlyToggle,
    ManageOrganizationButton,
    HelpCenter,
    SidebarMenu,
    SidebarPreferences,
    ScrollScrim,
    PortalTarget,
    TrialWidget: defineAsyncComponent(
      () => import('jh_else_ee/contextual_sidebar/components/trial_widget.vue'),
    ),
  },
  mixins: [Tracking.mixin(), glFeatureFlagsMixin()],
  i18n: {
    primaryNavigation: s__('Navigation|Primary navigation'),
    productMark: s__('Navigation|G'),
    productName: 'GitLab',
    search: s__('Navigation|Search or go to…'),
  },
  inject: ['showTrialWidget'],
  provide() {
    return {
      isIconOnly: computed(() => this.isIconOnly),
      panelType: this.sidebarData.panel_type,
    };
  },
  props: {
    sidebarData: {
      type: Object,
      required: true,
    },
  },
  data() {
    const navMode = this.readNavMode();

    return {
      sidebarState,
      isMouseover: false,
      isAnimatable: false,
      wasToggledManually: false,
      // User's chosen navigation mode (persisted), one of SIDEBAR_NAV_MODE_*.
      navMode,
      // Last mode the server confirmed, for logged-in users.
      navModeSaved: navMode,
      navModeSaving: false,
    };
  },
  computed: {
    menuItems() {
      return this.sidebarData.current_menu_items || [];
    },
    currentContext() {
      return this.sidebarData.current_context?.item || null;
    },
    contextName() {
      return this.currentContext?.name || this.sidebarData.current_context_header;
    },
    contextNamespace() {
      return this.currentContext?.namespace || this.sidebarData.current_context_header;
    },
    sidebarClasses() {
      return {
        'super-sidebar-is-icon-only': this.isIconOnly,
        'super-sidebar-is-mobile': this.sidebarState.isMobile,
        'super-sidebar-animatable': this.isAnimatable,
        'super-sidebar-toggled-manually': this.wasToggledManually,
      };
    },
    canIconOnly() {
      return !this.sidebarState.isMobile;
    },
    isIconOnly() {
      return this.canIconOnly && this.sidebarState.isIconOnly;
    },
    manageOrganizationPath() {
      return this.sidebarData.manage_organization_link;
    },
    isInOrganizationAdminArea() {
      return this.sidebarData.panel_type === PANEL_TYPES.ORGANIZATION_ADMIN;
    },
    panelType() {
      return this.sidebarData.panel_type;
    },
    // Mirror of SidebarMenu#showUnpinnedItems: the control only makes sense when
    // the flag hides unpinned items for a pinnable, non-organization panel.
    canToggleOldCategories() {
      return (
        this.glFeatures.hideUnpinnedSidebarItems &&
        PANELS_WITH_HIDEABLE_UNPINNED_ITEMS.includes(this.panelType)
      );
    },
    showOldCategories() {
      return this.navMode === SIDEBAR_NAV_MODE_FULL;
    },
    showFooterSettingsDisclosure() {
      return this.glFeatures.hideUnpinnedSidebarItems;
    },
  },
  watch: {
    'sidebarState.isCollapsed': {
      handler(collapsed) {
        this.setupFocusTrapListener();

        if (!collapsed) {
          this.$nextTick(() => {
            this.firstFocusableElement()?.focus();
          });
        }
      },
    },
  },
  created() {
    const {
      is_logged_in: isLoggedIn,
      current_context: currentContext,
      username,
    } = this.sidebarData;
    if (isLoggedIn && currentContext.namespace) {
      trackContextAccess(username, currentContext);
    }
  },
  mounted() {
    this.setupFocusTrapListener();
    Mousetrap.bind(keysFor(TOGGLE_SUPER_SIDEBAR), this.toggleSidebar);

    this.$nextTick(() => {
      this.isAnimatable = true;
    });

    // The ref is missing when the sidebar has no menu items.
    if (this.glFeatures.hideUnpinnedSidebarItems && this.$refs.contextualNav) {
      this.destroySpotlightHover = initSpotlightHover(this.$refs.contextualNav);
    }
  },
  beforeUnmount() {
    this.destroySpotlightHover?.();
    document.removeEventListener('keydown', this.focusTrap);
    Mousetrap.unbind(keysFor(TOGGLE_SUPER_SIDEBAR));
  },
  methods: {
    toggleSidebar() {
      if (this.canIconOnly) {
        this.wasToggledManually = true;
        toggleSuperSidebarIconOnly();
      } else {
        // on mobile
        toggleSuperSidebarCollapsed(!isCollapsed());
      }
    },
    isOverlapping() {
      return GlBreakpointInstance.windowWidth() < breakpoints.xl;
    },
    setupFocusTrapListener() {
      /**
       * Only trap focus when sidebar displays over page content to avoid
       * focus moving to page content and being obscured by the sidebar
       */
      if (this.isOverlapping() && !this.sidebarState.isCollapsed) {
        document.addEventListener('keydown', this.focusTrap);
      } else {
        document.removeEventListener('keydown', this.focusTrap);
      }
    },
    collapseSidebar() {
      toggleSuperSidebarCollapsed(true);
    },
    openGlobalSearch() {
      document.dispatchEvent(new CustomEvent(EVENT_OPEN_GLOBAL_SEARCH));
    },
    handleEscKey() {
      if (this.isOverlapping()) {
        this.collapseSidebar();
        document.querySelector(`.${JS_TOGGLE_EXPAND_CLASS}`)?.focus();
      }
    },
    firstFocusableElement() {
      return this.focusableElements()[0];
    },
    lastFocusableElement() {
      const focusableElements = this.focusableElements();
      return focusableElements[focusableElements.length - 1];
    },
    focusableElements() {
      return [
        ...this.$refs.sidebar.querySelectorAll(
          'a[href], button:not([disabled]), [tabindex]:not([tabindex="-1"])',
        ),
      ];
    },
    focusTrap(event) {
      const { keyCode, shiftKey } = event;
      const firstFocusableElement = this.firstFocusableElement();
      const lastFocusableElement = this.lastFocusableElement();

      if (keyCode !== TAB_KEY_CODE || !firstFocusableElement || !lastFocusableElement) return;

      if (shiftKey) {
        if (document.activeElement === firstFocusableElement) {
          lastFocusableElement.focus();
          event.preventDefault();
        }
      } else if (document.activeElement === lastFocusableElement) {
        firstFocusableElement.focus();
        event.preventDefault();
      }
    },
    handleTransitionEnd() {
      this.wasToggledManually = false;
    },
    readNavMode() {
      let stored = null;

      if (this.sidebarData.is_logged_in) {
        stored = this.sidebarData.sidebar_navigation_mode;
      } else if (AccessorUtilities.canUseLocalStorage()) {
        stored = localStorage.getItem(SIDEBAR_NAV_MODE_STORAGE_KEY);
      }

      // Retired modes (pinned_only, grouped_pins) fall back to compact here.
      return SIDEBAR_NAV_MODES.includes(stored) ? stored : SIDEBAR_NAV_MODE_COMPACT;
    },
    setNavMode(mode) {
      this.navMode = mode;

      if (this.sidebarData.is_logged_in) {
        this.persistNavMode();
      }
      if (AccessorUtilities.canUseLocalStorage()) {
        localStorage.setItem(SIDEBAR_NAV_MODE_STORAGE_KEY, mode);
      }
    },
    async persistNavMode() {
      // One request at a time keeps server writes in selection order.
      if (this.navModeSaving) return;
      this.navModeSaving = true;

      try {
        while (this.navMode !== this.navModeSaved) {
          const mode = this.navMode;
          // eslint-disable-next-line no-await-in-loop
          const { data } = await this.$apollo.mutate({
            mutation: updateSidebarNavigationModeMutation,
            variables: { mode: SIDEBAR_NAV_MODE_GRAPHQL_VALUES[mode] },
          });
          const errors = data?.userPreferencesUpdate?.errors;

          if (errors?.length) throw new Error(errors.join(', '));

          this.navModeSaved = mode;
        }
      } catch (e) {
        // Override gon.feature_category as this code loads on all pages
        Sentry.captureException(e, { tags: { feature_category: 'navigation' } });
      } finally {
        this.navModeSaving = false;
      }
    },
  },
};
</script>

<template>
  <div v-if="menuItems.length" class="super-sidebar-wrapper m3-shell-sidebar-wrapper">
    <div ref="overlay" class="super-sidebar-overlay" @click="collapseSidebar"></div>
    <nav
      id="super-sidebar"
      ref="sidebar"
      aria-labelledby="super-sidebar-heading"
      class="super-sidebar m3-shell-sidebar"
      :class="sidebarClasses"
      data-testid="super-sidebar"
      :inert="sidebarState.isCollapsed"
      @mouseenter="isMouseover = true"
      @mouseleave="isMouseover = false"
      @keydown.esc="handleEscKey"
      @transitionend="handleTransitionEnd"
    >
      <h2 id="super-sidebar-heading" class="gl-sr-only">
        {{ s__('Navigation|Primary navigation') }}
      </h2>
      <div
        ref="contextualNav"
        class="contextual-nav m3-shell-sidebar-content gl-flex gl-grow gl-flex-col gl-overflow-hidden"
        :class="{ 'super-sidebar-spotlight': glFeatures.hideUnpinnedSidebarItems }"
      >
        <div v-if="!isIconOnly" class="m3-shell-sidebar-header">
          <div class="m3-shell-sidebar-brand" aria-hidden="true">
            <span class="m3-shell-sidebar-brand-mark">{{ $options.i18n.productMark }}</span>
            <span class="m3-shell-sidebar-brand-name">{{ $options.i18n.productName }}</span>
          </div>
          <a
            v-if="currentContext"
            id="super-sidebar-context-header"
            :href="currentContext.webPath"
            class="super-sidebar-context-header m3-shell-sidebar-context-card"
          >
            <gl-avatar
              :src="currentContext.avatarUrl"
              :entity-id="currentContext.id"
              :entity-name="currentContext.name"
              :size="32"
              shape="rect"
            />
            <span class="m3-shell-sidebar-context-copy">
              <span class="m3-shell-sidebar-context-name">{{ contextName }}</span>
              <span class="m3-shell-sidebar-context-namespace">{{ contextNamespace }}</span>
            </span>
          </a>
          <div
            v-else-if="sidebarData.current_context_header"
            id="super-sidebar-context-header"
            class="super-sidebar-context-header m3-shell-sidebar-context-card m3-shell-sidebar-context-card-static"
          >
            <span class="m3-shell-sidebar-context-copy">
              <span class="m3-shell-sidebar-context-name">{{
                sidebarData.current_context_header
              }}</span>
            </span>
          </div>
          <button
            type="button"
            class="m3-shell-sidebar-search"
            :aria-label="$options.i18n.search"
            data-testid="super-sidebar-search-button"
            @click="openGlobalSearch"
          >
            <gl-icon name="search" :size="16" />
            <span class="m3-shell-sidebar-search-label">{{ $options.i18n.search }}</span>
            <kbd class="m3-shell-sidebar-search-shortcut">/</kbd>
          </button>
        </div>
        <scroll-scrim class="gl-grow" data-testid="nav-container">
          <sidebar-menu
            v-if="menuItems.length"
            ref="sidebarMenu"
            :items="menuItems"
            :is-logged-in="sidebarData.is_logged_in"
            :panel-type="sidebarData.panel_type"
            :pinned-item-ids="sidebarData.pinned_items"
            :show-feature-library-shimmer="sidebarData.show_feature_library_shimmer"
            :show-old-categories="showOldCategories"
            :show-tailored-navigation-onboarding="sidebarData.show_tailored_navigation_onboarding"
            :nav-mode="navMode"
            @nav-mode-change="setNavMode"
          />
        </scroll-scrim>
        <portal-target
          v-if="showFooterSettingsDisclosure"
          :name="$options.settingsDisclosurePortalName"
          class="gl-px-3"
        />
        <div v-if="showTrialWidget && !isIconOnly" class="gl-p-2">
          <trial-widget
            class="gl-relative gl-mb-1 gl-flex gl-items-center gl-rounded-[.75rem] gl-p-3 gl-leading-normal !gl-text-default !gl-no-underline"
          />
        </div>
        <div v-if="manageOrganizationPath" class="gl-px-3 gl-pt-3">
          <manage-organization-button
            :href="manageOrganizationPath"
            :is-exit="isInOrganizationAdminArea"
          />
        </div>
        <help-center
          v-if="canIconOnly"
          ref="helpCenter"
          :sidebar-data="sidebarData"
          class="gl-p-3"
          :class="{ 'gl-pt-0': glFeatures.hideUnpinnedSidebarItems }"
        />
        <div v-else class="gl-px-3 gl-py-2">
          <div class="gl-flex gl-flex-col gl-justify-end">
            <help-center ref="helpCenter" :sidebar-data="sidebarData" />
          </div>
        </div>
        <div v-if="canIconOnly" class="-gl-mt-2 gl-hidden gl-px-3 gl-pb-3 xl:gl-block">
          <icon-only-toggle @toggle="toggleSidebar" />
        </div>
      </div>
    </nav>
    <a
      v-for="shortcutLink in sidebarData.shortcut_links"
      :key="shortcutLink.href"
      :href="shortcutLink.href"
      :class="shortcutLink.css_class"
      class="gl-hidden"
    >
      {{ shortcutLink.title }}
    </a>
  </div>
</template>
