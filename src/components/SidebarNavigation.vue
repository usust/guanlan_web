<script setup lang="ts">
import { useRoute } from 'vue-router'
import { Box, Collection, DataAnalysis, DataBoard, Files, FolderOpened, Football, Monitor, Operation, Setting, User } from '@element-plus/icons-vue'
import { usePlayerActivities } from '../stores/playerActivities'
import { platformPages } from '../router/platform'

defineProps<{ admin: boolean; label: string }>()
const emit = defineEmits<{ navigate: [] }>()
const route = useRoute()
const activities = usePlayerActivities()
const platformIcons = { basic: Setting, data: DataAnalysis, storage: FolderOpened, runtime: Monitor }

const adminGroups = [
  {
    title: '',
    links: [
      { to: '/admin', label: '管理首页', icon: DataBoard },
      { to: '/admin/sets', label: '竞赛管理', icon: Football },
      { to: '/admin/questions', label: '赛题实例', icon: Collection },
      { to: '/admin/users', label: '用户管理', icon: User },
    ],
  },
  {
    title: '赛题资源管理',
    links: [
      { to: '/admin/question-types', label: '题目属性配置', icon: Operation },
      { to: '/admin/question-resources', label: '赛题资源目录', icon: Box },
      { to: '/admin/activity-archives', label: '竞赛与练习集', icon: Files },
    ],
  },
  {
    title: '平台管理',
    links: platformPages.map(page => ({ to: page.path, label: page.title, icon: platformIcons[page.section] })),
  },
]

function selectActivity(id: string) {
  if (route.path === '/player' && route.hash === `#activity-${id}`) {
    document.getElementById(`activity-${id}`)?.focus()
  }
  emit('navigate')
}

function isActive(path: string): boolean {
  if (path === '/admin/sets' && route.path === '/admin/competitions/create') return true
  return route.path === path || (path !== '/admin' && route.path.startsWith(`${path}/`))
}
</script>

<template>
  <nav :aria-label="label" class="sidebar-nav">
    <ul v-if="!admin" class="sidebar-links activity-links" aria-label="活动列表">
      <li v-for="activity in activities.items" :key="activity.id">
        <router-link
          :to="{ path: '/player', hash: `#activity-${activity.id}` }"
          :aria-current="route.params.id === activity.id || route.hash === `#activity-${activity.id}` ? 'location' : undefined"
          @click="selectActivity(activity.id)"
        >{{ activity.title }}</router-link>
      </li>
    </ul>
    <template v-else>
      <div v-for="group in adminGroups" :key="group.title" :class="{ 'sidebar-group': group.title }">
        <h2 v-if="group.title" class="sidebar-group-title">{{ group.title }}</h2>
        <div class="sidebar-links">
          <router-link
            v-for="item in group.links"
            :key="item.to"
            :to="item.to"
            :aria-current="isActive(item.to) ? 'page' : undefined"
            @click="emit('navigate')"
          >
            <el-icon aria-hidden="true"><component :is="item.icon" /></el-icon>
            <span>{{ item.label }}</span>
          </router-link>
        </div>
      </div>
    </template>
  </nav>
</template>

<style scoped>
.activity-links { list-style: none; margin: 0; padding: 0; }
.activity-links a { overflow-wrap: anywhere; }
.activity-links a[aria-current] { color: var(--accent); background: var(--selection); font-weight: 600; }
</style>
