import '~/commons';
// Configure the JS path helpers with the relative URL root before any sidebar
// component renders. Otherwise helpers like `destroyUserSessionPath()` emit
// paths without the root (e.g. `/users/sign_out` instead of
// `/relative/users/sign_out`) on relative URL installations. Unlike `main.js`,
// this entrypoint does not import `~/behaviors`, where this is configured.
import '~/behaviors/configure_path_helpers';
import {
  initSuperSidebar,
  initPageBreadcrumbs,
  getSuperSidebarData,
  initSuperTopbar,
  initSettingsSideNav,
} from '~/super_sidebar/super_sidebar_bundle';
import { mountAuthenticatedShell, mountFeatureLayer, mountSidebar } from '~/material_system/mounts';

const superSidebarData = getSuperSidebarData();
const materialSidebarHost = document.querySelector('.m3-shell-sidebar-host[data-material-shell]');
const materialTopbarHost = document.querySelector('.m3-shell-topbar-host[data-material-shell]');

// The feature layer only joins the Material shell, never the stock GitLab layout.
const { feature } = materialSidebarHost ? mountFeatureLayer() : {};

if (materialSidebarHost && superSidebarData) {
  mountSidebar(materialSidebarHost, { data: superSidebarData.sidebarData, feature });
} else if (superSidebarData) {
  initSuperSidebar(superSidebarData);
}

const pageOwnsTopbar = Boolean(
  document.querySelector(
    '#js-material-admin, #js-material-build, #js-material-pipelines, [data-material-topbar-owner]',
  ),
);
if (materialTopbarHost && superSidebarData) {
  if (pageOwnsTopbar) {
    materialTopbarHost.hidden = true;
  } else {
    mountAuthenticatedShell(materialTopbarHost, { data: superSidebarData.sidebarData, feature });
  }
} else if (superSidebarData) {
  initSuperTopbar(superSidebarData);
}
initPageBreadcrumbs();
