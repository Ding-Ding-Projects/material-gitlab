<script>
import { normalizeRender } from '~/lib/utils/vue3compat/normalize_render';

export default normalizeRender({
  name: 'SecurityScansProvider',
  inheritAttrs: false,
  emits: ['enabled-scans-change'],
  mounted() {
    this.$emit('enabled-scans-change', false);
  },
  render() {
    return null;
  },
});
</script>
