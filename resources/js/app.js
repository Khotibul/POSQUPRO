import './bootstrap';
import { createApp, h } from 'vue';
import { createInertiaApp } from '@inertiajs/vue3';
import { resolvePageComponent } from 'laravel-vite-plugin/inertia-helpers';
import { router } from '@inertiajs/vue3';

// Inertia v3 removed the router.get/post/put/patch/delete shorthand methods.
// Restore them as thin wrappers around router.visit so existing call sites keep working.
router.get = (url, data = {}, options = {}) => router.visit(url, { method: 'get', data, ...options });
router.post = (url, data = {}, options = {}) => router.visit(url, { method: 'post', data, ...options });
router.put = (url, data = {}, options = {}) => router.visit(url, { method: 'put', data, ...options });
router.patch = (url, data = {}, options = {}) => router.visit(url, { method: 'patch', data, ...options });
router.delete = (url, options = {}) => router.visit(url, { method: 'delete', ...options });

createInertiaApp({
    resolve: (name) => resolvePageComponent(`./Pages/${name}.vue`, import.meta.glob('./Pages/**/*.vue')),
    setup({ el, App, props, plugin }) {
        createApp({ render: () => h(App, props) })
            .use(plugin)
            .mount(el);
    },
    progress: {
        color: '#4B5563',
    },
});
