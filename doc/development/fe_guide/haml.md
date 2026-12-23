---
stage: none
group: unassigned
info: Any user with at least the Maintainer role can merge updates to this content. For details, see <https://docs.gitlab.com/development/development_processes/#development-guidelines-review>.
title: HAML
---

[HAML](https://haml.info/) is the [Ruby on Rails](https://rubyonrails.org/) template language that GitLab uses.

## HAML and our Pajamas Design System

[GitLab UI](https://gitlab-org.gitlab.io/gitlab-ui/) is a Vue component library that conforms
to the [Pajamas design system](https://design.gitlab.com/). Many of these components
rely on JavaScript and therefore can only be used in Vue.

However, some of the simpler components (such as buttons, checkboxes, or form inputs) can be
used in HAML:

- Some of the Pajamas components are available as a [ViewComponent](view_component.md#pajamas-components). Use these when possible.
- If no ViewComponent exists, why not go ahead and create it? Talk to the [Design System](https://handbook.gitlab.com/handbook/engineering/development/dev/foundations/design-system/) team if you need help.
- As a fallback, this can be done by applying the correct CSS classes to the elements.
- Tooltips and popovers need no ViewComponent. See [Use tooltips and popovers](#use-tooltips-and-popovers).
- A custom [Ruby on Rails form builder](https://gitlab.com/gitlab-org/gitlab/-/blob/7c108df101e86d8a27d69df2b5b1ff1fc24133c5/lib/gitlab/form_builders/gitlab_ui_form_builder.rb)
  exists to help use GitLab UI components in HAML forms.

### Use tooltips and popovers

`app/assets/javascripts/main.js` initializes tooltips and popovers on every page, so you add
them with a class or data attribute on any element. Use a button as the trigger so that keyboard
users can reach the content. See the Pajamas guidance for
[tooltips](https://design.gitlab.com/components/tooltip) and
[popovers](https://design.gitlab.com/components/popover).

For a tooltip, add the `has-tooltip` class and a `title` attribute:

```haml
= render Pajamas::ButtonComponent.new(icon: 'pencil', button_options: { class: 'has-tooltip', title: _('Edit comment'), 'aria-label': _('Edit comment') })
```

For a popover, add `data-toggle="popover"` with `data-title` and `data-content` attributes:

```haml
= render Pajamas::ButtonComponent.new(icon: 'question-o', button_options: { 'aria-label': _('Who can approve?'), data: { toggle: 'popover', triggers: 'click blur', title: _('Who can approve?'), content: _('Maintainers.') } })
```

### Use the GitLab UI form builder

To use the GitLab UI form builder:

1. Change `form_for` to `gitlab_ui_form_for`.
1. Change `f.check_box` to `f.gitlab_ui_checkbox_component`.
1. Remove `f.label` and instead pass the label as the second argument in `f.gitlab_ui_checkbox_component`.

For example:

- Before:

  ```haml
  = form_for @group do |f|
    .form-group.gl-mb-3
      .gl-form-checkbox.custom-control.custom-checkbox
        = f.check_box :prevent_sharing_groups_outside_hierarchy, disabled: !can_change_prevent_sharing_groups_outside_hierarchy?(@group), class: 'custom-control-input'
        = f.label :prevent_sharing_groups_outside_hierarchy, class: 'custom-control-label' do
          %span
            = safe_format(s_('GroupSettings|Prevent members from sending invitations to groups outside of %{group} and its subgroups.'), group: link_to_group(@group))
          %p.help-text= prevent_sharing_groups_outside_hierarchy_help_text(@group)

    .form-group.gl-mb-3
      .gl-form-checkbox.custom-control.custom-checkbox
        = f.check_box :lfs_enabled, checked: @group.lfs_enabled?, class: 'custom-control-input'
        = f.label :lfs_enabled, class: 'custom-control-label' do
          %span
            = _('Allow projects within this group to use Git LFS')
            = link_to sprite_icon('question-o'), help_page_path('topics/git/lfs/_index.md')
          %p.help-text= _('This setting can be overridden in each project.')
  ```

- After:

  ```haml
  = gitlab_ui_form_for @group do |f|
    .form-group.gl-mb-3
      = f.gitlab_ui_checkbox_component :prevent_sharing_groups_outside_hierarchy,
          safe_format(s_('GroupSettings|Prevent members from sending invitations to groups outside of %{group} and its subgroups.'), group: link_to_group(@group)),
          help_text: prevent_sharing_groups_outside_hierarchy_help_text(@group),
          checkbox_options: { disabled: !can_change_prevent_sharing_groups_outside_hierarchy?(@group) }

    .form-group.gl-mb-3
      = f.gitlab_ui_checkbox_component :lfs_enabled, checkbox_options: { checked: @group.lfs_enabled? } do |c|
        - c.with_label do
          = _('Allow projects within this group to use Git LFS')
          = link_to sprite_icon('question-o'), help_page_path('topics/git/lfs/_index.md')
        - c.with_help_text do
          = _('This setting can be overridden in each project.')
  ```

### Available components

When using the GitLab UI form builder, the following components are available for use in HAML.

> [!note]
> Currently only the listed components are available but more components are planned.

#### `gitlab_ui_checkbox_component`

[GitLab UI Docs](https://gitlab-org.gitlab.io/gitlab-ui/?path=/story/base-form-form-checkbox--default)

##### Arguments

| Argument           | Type     | Required (default value) | Description |
|--------------------|----------|--------------------------|-------------|
| `method`           | `Symbol` | `true`                   | Attribute on the object passed to `gitlab_ui_form_for`. |
| `label`            | `String` | `false` (`nil`)          | Checkbox label. `label` slot can be used instead of this argument if HTML is needed. |
| `help_text`        | `String` | `false` (`nil`)          | Help text displayed below the checkbox. `help_text` slot can be used instead of this argument if HTML is needed. |
| `checkbox_options` | `Hash`   | `false` (`{}`)           | Options that are passed to [Rails `check_box` method](https://api.rubyonrails.org/classes/ActionView/Helpers/FormBuilder.html#method-i-check_box). |
| `checked_value`    | `String` | `false` (`'1'`)          | Value when checkbox is checked. |
| `unchecked_value`  | `String` | `false` (`'0'`)          | Value when checkbox is unchecked. |
| `label_options`    | `Hash`   | `false` (`{}`)           | Options that are passed to [Rails `label` method](https://api.rubyonrails.org/classes/ActionView/Helpers/FormBuilder.html#method-i-label). |

##### Slots

This component supports [ViewComponent slots](https://viewcomponent.org/guide/slots.html).

| Slot        | Description |
|-------------|-------------|
| `label`     | Checkbox label content. This slot can be used instead of the `label` argument. |
| `help_text` | Help text content displayed below the checkbox. This slot can be used instead of the `help_text` argument. |

#### `gitlab_ui_radio_component`

[GitLab UI Docs](https://gitlab-org.gitlab.io/gitlab-ui/?path=/story/base-form-form-radio--default)

##### Arguments

| Argument        | Type     | Required (default value) | Description |
|-----------------|----------|--------------------------|-------------|
| `method`        | `Symbol` | `true`                   | Attribute on the object passed to `gitlab_ui_form_for`. |
| `value`         | `Symbol` | `true`                   | The value of the radio tag. |
| `label`         | `String` | `false` (`nil`)          | Radio label. `label` slot can be used instead of this argument if HTML content is needed inside the label. |
| `help_text`     | `String` | `false` (`nil`)          | Help text displayed below the radio button. `help_text` slot can be used instead of this argument if HTML content is needed inside the help text. |
| `radio_options` | `Hash`   | `false` (`{}`)           | Options that are passed to [Rails `radio_button` method](https://api.rubyonrails.org/classes/ActionView/Helpers/FormBuilder.html#method-i-radio_button). |
| `label_options` | `Hash`   | `false` (`{}`)           | Options that are passed to [Rails `label` method](https://api.rubyonrails.org/classes/ActionView/Helpers/FormBuilder.html#method-i-label). |

##### Slots

This component supports [ViewComponent slots](https://viewcomponent.org/guide/slots.html).

| Slot        | Description |
|-------------|-------------|
| `label`     | Checkbox label content. This slot can be used instead of the `label` argument. |
| `help_text` | Help text content displayed below the radio button. This slot can be used instead of the `help_text` argument. |
