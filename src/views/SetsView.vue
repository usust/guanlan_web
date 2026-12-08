<script setup lang="ts">
import { computed, nextTick, onMounted, onUnmounted, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import { ArrowDown, Calendar, Close, Plus, Right } from '@element-plus/icons-vue'
import { api, errorMessage } from '../api'
import CompetitionResults from '../components/CompetitionResults.vue'
import ArchiveActivityDialog from '../components/ArchiveActivityDialog.vue'
import { canArchiveSet, catalogApi } from '../questionResources'
import { usePlayerActivities } from '../stores/playerActivities'
import { useAuthStore } from '../stores/auth'
import type { ChallengeSet, CompetitionListItem } from '../types'
const auth = useAuthStore()
const admin = computed(() => auth.user?.role === 'ADMIN')
const router = useRouter()
const route = useRoute()
const createPage = computed(() => route.path === '/admin/competitions/create')
const draft = ref({ title: '', description: '', starts_at: Date.now(), ends_at: Date.now() + 7 * 86400000 })
const activities = usePlayerActivities()
const adminItems = ref<CompetitionListItem[]>([])
const items = computed(() => admin.value ? adminItems.value : activities.items ?? [])
const results = ref<{ set: ChallengeSet; view: 'leaderboard' | 'history' } | null>(null)
const resultsSidebar = ref<HTMLElement | null>(null)
let resultsTrigger: HTMLElement | null = null

async function openResults(set: ChallengeSet, view: 'leaderboard' | 'history', event: MouseEvent) {
  resultsTrigger = event.currentTarget as HTMLElement
  results.value = { set, view }
  await nextTick()
  resultsSidebar.value?.focus({ preventScroll: true })
}
function closeResults() {
  results.value = null
  resultsTrigger?.focus()
}

const now = ref(Date.now())
const clock = window.setInterval(() => { now.value = Date.now() }, 1000)
onUnmounted(() => window.clearInterval(clock))
const archiveIds = ref<Map<string, string>>()
const archiveTarget = ref<ChallengeSet>()
const adminLoading = ref(false)
const adminError = ref('')
const loading = computed(() => admin.value ? adminLoading.value : activities.loading)
const error = computed(() => admin.value ? adminError.value : activities.error)
const creating = ref(false)
const acting = ref('')
async function load() {
  adminLoading.value = true; adminError.value = ''
  try {
    adminItems.value = (await api.sets()).items
    if (admin.value && items.value.length) {
      const { items: archives } = await catalogApi.archives()
      archiveIds.value = new Map(archives.map(item => [item.set_id, item.id]))
    }
  } catch (e) { adminError.value = errorMessage(e) } finally { adminLoading.value = false }
}
async function create() {
  if (creating.value) return
  creating.value = true
  try {
    if (!draft.value.title.trim()) { ElMessage.warning('请输入竞赛名称'); return }
    if (draft.value.ends_at <= draft.value.starts_at) { ElMessage.warning('结束时间必须晚于开始时间'); return }
    const result = await api.saveSet({ id: '', ...draft.value, title: draft.value.title.trim(), status: 'DRAFT', version: 0, questions: [] })
    await router.push(`/admin/sets/${result.set.id}?choose=1`)
  } catch (e) { ElMessage.error(errorMessage(e)) } finally { creating.value = false }
}
async function manageActivity(item: ChallengeSet, action: 'publish' | 'close' | 'delete') {
  if (acting.value) return
  acting.value = item.id
  try {
    const title = { publish: '上架活动', close: '下架活动', delete: '删除活动' }[action]
    let message: string
    if (action === 'publish') {
      const { set } = await api.set(item.id)
      if (set.questions.some(question => question.environment && !question.runtime_ready)) {
        ElMessage.warning('请先在「管理内容」中完成容器题的运行验收。')
        return
      }
      message = `上架「${item.title}」后，选手可在活动开放时间内提交答案。`
      const missingFlags = set.questions.flatMap(question => question.subtasks).filter(task => !task.flag_configured).length
      if (missingFlags) message += ` 当前有 ${missingFlags} 个小题尚未设置 Flag。`
    } else if (action === 'close') {
      message = `下架「${item.title}」后，选手将无法查看或提交，已有成绩会保留。`
    } else {
      message = `确定永久删除「${item.title}」？本场活动的选题、提交记录、成绩和运行环境将一并删除。已保存的活动归档会保留。`
    }
    try {
      await ElMessageBox.confirm(message, title, {
        type: 'warning', confirmButtonText: action === 'delete' ? '永久删除' : title, cancelButtonText: '取消',
      })
    } catch { return }
    if (action === 'delete') {
      await api.deleteSet(item.id, item.version)
      ElMessage.success('活动已删除')
    } else {
      await api.setStatus(item.id, action === 'publish' ? 'PUBLISHED' : 'CLOSED', item.version)
      ElMessage.success(action === 'publish' ? '活动已上架' : '活动已下架')
    }
    await load()
  } catch (e) {
    ElMessage.error(errorMessage(e))
    await load()
  } finally { acting.value = '' }
}
function label(item: ChallengeSet) {
  if (item.status === 'DRAFT') return '草稿'
  if (item.status === 'CLOSED') return '已下架'
  if (now.value >= item.ends_at) return '已结束'
  return now.value < item.starts_at ? '即将开放' : '进行中'
}
const scheduleFormat = new Intl.DateTimeFormat('zh-CN', { year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' })
watch(createPage, creating => {
  adminError.value = ''
  archiveIds.value = undefined
  archiveTarget.value = undefined
  if (!creating && admin.value) void load()
}, { immediate: true })

const selectedActivity = computed(() => admin.value ? undefined : items.value.find(item => `#activity-${item.id}` === route.hash)?.id)
function focusActivity() {
  if (!selectedActivity.value) return
  const card = document.getElementById(`activity-${selectedActivity.value}`)
  card?.focus({ preventScroll: true })
  card?.scrollIntoView({ block: 'nearest' })
}
onMounted(focusActivity)
watch(selectedActivity, () => {
  results.value = null
  focusActivity()
}, { flush: 'post' })
</script>
<template>
  <section v-if="createPage">
    <el-card shadow="never"><el-form label-position="top" :disabled="creating" @submit.prevent="create">
      <el-form-item label="竞赛名称" required><el-input v-model="draft.title" maxlength="100" placeholder="请输入竞赛名称" /></el-form-item>
      <el-form-item label="竞赛介绍"><el-input v-model="draft.description" type="textarea" :rows="3" maxlength="5000" /></el-form-item>
      <div class="two-columns"><el-form-item label="开始时间" required><el-date-picker v-model="draft.starts_at" type="datetime" value-format="x" :clearable="false" @change="draft.starts_at = Number(draft.starts_at)" /></el-form-item><el-form-item label="结束时间" required><el-date-picker v-model="draft.ends_at" type="datetime" value-format="x" :clearable="false" @change="draft.ends_at = Number(draft.ends_at)" /></el-form-item></div>
      <el-button type="primary" native-type="submit" :loading="creating">创建并选择题目</el-button><el-button @click="router.push('/admin/sets')">返回列表</el-button>
    </el-form></el-card>
  </section>
  <section v-else :class="{ 'with-results': !admin && results }">
    <div v-if="admin" class="button-row page-actions">
      <el-button type="primary" :icon="Plus" :loading="creating" @click="router.push('/admin/competitions/create')">创建竞赛</el-button>
    </div>
    <el-alert v-if="error" :title="error" type="error" :closable="false" class="form-alert" />
    <div v-loading="loading" class="set-grid" :aria-busy="loading">
      <el-card v-for="item in items" :key="item.id" :class="{ 'selected-activity': selectedActivity === item.id }" :id="admin ? undefined : `activity-${item.id}`" :tabindex="admin ? undefined : -1" shadow="never" class="set-card">
        <div class="card-heading"><h2><router-link v-if="!admin" :to="`/player/sets/${item.id}`">{{ item.title }}</router-link><template v-else>{{ item.title }}</template></h2><el-tag size="small" :type="item.status === 'DRAFT' ? 'info' : label(item) === '进行中' ? 'success' : 'warning'">{{ label(item) }}</el-tag></div>
        <p v-if="item.description" class="muted description-text">{{ item.description }}</p>
        <dl v-if="!admin && item.player_stats" class="set-stats">
          <div><dt>总分</dt><dd>{{ item.player_stats.total_points }}</dd></div>
          <div><dt>道题目</dt><dd>{{ item.player_stats.question_count }}</dd></div>
          <div><dt>已解小题</dt><dd>{{ item.player_stats.solved_subtasks }}</dd></div>
        </dl>
        <div v-if="!admin" class="set-dates">
          <div><span>开始时间</span><time :datetime="new Date(item.starts_at).toISOString()">{{ scheduleFormat.format(item.starts_at) }}</time></div>
          <div><span>结束时间</span><time :datetime="new Date(item.ends_at).toISOString()">{{ scheduleFormat.format(item.ends_at) }}</time></div>
        </div>
        <div v-else class="set-schedule"><el-icon aria-hidden="true"><Calendar /></el-icon><span>{{ scheduleFormat.formatRange(item.starts_at, item.ends_at) }}</span></div>
        <div class="button-row">
          <router-link class="set-link" :to="`/${admin ? 'admin' : 'player'}/sets/${item.id}`">{{ admin ? '管理内容' : '查看题目' }}<el-icon aria-hidden="true"><Right /></el-icon></router-link>
          <template v-if="!admin">
            <el-button text :aria-controls="results ? 'competition-results-sidebar' : undefined" :aria-expanded="results?.set.id === item.id && results.view === 'leaderboard'" @click="openResults(item, 'leaderboard', $event)">排行榜</el-button>
            <el-button text :aria-controls="results ? 'competition-results-sidebar' : undefined" :aria-expanded="results?.set.id === item.id && results.view === 'history'" @click="openResults(item, 'history', $event)">我的提交</el-button>
          </template>
          <el-dropdown v-else trigger="click" placement="bottom-start" :disabled="!!acting">
            <el-button text type="primary" :loading="acting === item.id" :disabled="!!acting">更多操作<el-icon class="el-icon--right"><ArrowDown /></el-icon></el-button>
            <template #dropdown>
              <el-dropdown-menu>
                <el-dropdown-item v-if="item.status === 'PUBLISHED'" @click="manageActivity(item, 'close')">下架活动</el-dropdown-item>
                <el-dropdown-item v-else @click="manageActivity(item, 'publish')">上架活动</el-dropdown-item>
                <el-dropdown-item v-if="archiveIds?.has(item.id)" @click="router.push(`/admin/activity-archives/${archiveIds.get(item.id)}`)">查看归档</el-dropdown-item>
                <el-dropdown-item v-else-if="archiveIds && canArchiveSet(item)" @click="archiveTarget = item">归档活动</el-dropdown-item>
                <el-dropdown-item divided :disabled="item.status === 'PUBLISHED'" @click="manageActivity(item, 'delete')">
                  <span :class="{ 'delete-action': item.status !== 'PUBLISHED' }">{{ item.status === 'PUBLISHED' ? '删除活动（请先下架）' : '删除活动' }}</span>
                </el-dropdown-item>
              </el-dropdown-menu>
            </template>
          </el-dropdown>
        </div>
      </el-card>
    </div>
    <el-empty v-if="!loading && !items.length && !error" :description="admin ? '暂无竞赛' : '暂无已发布的竞赛'" />
    <aside v-if="!admin && results" id="competition-results-sidebar" ref="resultsSidebar" class="results-sidebar" tabindex="-1" aria-labelledby="results-view results-set" @keydown.esc="closeResults">
      <header class="results-heading">
        <div>
          <h2 id="results-view">{{ results.view === 'leaderboard' ? '排行榜' : '我的提交' }}</h2>
          <p id="results-set">{{ results.set.title }}</p>
        </div>
        <el-button text circle :icon="Close" aria-label="关闭侧栏" @click="closeResults" />
      </header>
      <CompetitionResults :key="`${results.set.id}-${results.view}`" class="results-body" :set-id="results.set.id" :view="results.view" compact />
    </aside>
    <ArchiveActivityDialog v-if="admin && archiveTarget" :selected-set="archiveTarget" @close="archiveTarget = undefined" />
  </section>
</template>

<style scoped>
:global(.main-content:has(.results-sidebar)) { max-width: none; }
.with-results { display: grid; grid-template-columns: minmax(0, 1fr) clamp(280px, 24vw, 380px); align-items: start; gap: 20px; }
.with-results > .form-alert, .with-results > .el-empty { grid-column: 1 / -1; }
.set-card .el-button[aria-expanded="true"] { background: var(--selection); color: var(--accent); }
.results-sidebar { position: sticky; top: 14px; display: flex; flex-direction: column; min-width: 0; height: calc(100dvh - 96px); border: 1px solid var(--line); border-radius: 18px; background: var(--surface); box-shadow: var(--panel-shadow); }
.results-heading { display: flex; align-items: flex-start; justify-content: space-between; gap: 12px; padding: 18px; border-bottom: 1px solid var(--line); }
.results-heading p { margin: 4px 0 0; font-size: 13px; color: var(--muted); overflow-wrap: anywhere; }
.results-body { flex: 1; min-height: 0; overflow-y: auto; overscroll-behavior: contain; padding: 0 18px 14px; }
@media (max-width: 640px) {
  .with-results { display: block; }
  .results-sidebar { position: fixed; inset: 66px 8px 10px auto; z-index: 16; width: min(360px, calc(100% - 48px)); height: auto; box-shadow: var(--glass-shadow); }
}
.set-card :deep(.el-card__body) { display: flex; flex-direction: column; align-items: flex-start; flex: 1; gap: 14px; }
.set-card.selected-activity { border-color: var(--el-color-primary-light-5); }
.set-card .card-heading { width: 100%; }
.set-card h2 { min-width: 0; overflow-wrap: anywhere; }
.set-card .description-text { margin: 0; font-size: 14px; }
.set-card h2 a:hover { color: var(--accent); }
.set-stats { display: flex; flex-wrap: wrap; gap: 8px 16px; margin: 0; }
.set-stats > div { display: flex; align-items: baseline; gap: 5px; }
.set-stats dt, .set-dates span { font-size: 12px; color: var(--muted); }
.set-stats dd { order: -1; margin: 0; font-size: 18px; font-weight: 600; }
.set-dates { display: grid; gap: 5px; margin-top: auto; }
.set-dates > div { display: flex; flex-wrap: wrap; align-items: baseline; gap: 4px 10px; }
.set-dates time { font-size: 13px; font-variant-numeric: tabular-nums; }
.set-schedule { display: flex; align-items: baseline; gap: 8px; margin-top: auto; color: var(--muted); font-size: 12px; line-height: 1.6; }
.set-link { display: inline-flex; align-items: center; gap: 8px; border-radius: 99px; padding: 7px 12px; background: var(--el-color-primary-light-9); color: var(--accent); font-size: 13px; }
.delete-action { color: var(--el-color-danger); }
.set-link:hover { background: var(--selection); }
</style>
