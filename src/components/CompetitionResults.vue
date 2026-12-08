<script setup lang="ts">
import { ref, watch } from 'vue'
import { api, errorMessage } from '../api'
import type { Ranking, Submission } from '../types'

const props = defineProps<{ setId: string; view: 'leaderboard' | 'history'; compact?: boolean }>()
const ranks = ref<Ranking[]>([])
const submissions = ref<Submission[]>([])
const loading = ref(false)
const error = ref('')

watch(() => [props.setId, props.view] as const, async ([id, view], _, onCleanup) => {
  let current = true
  onCleanup(() => { current = false })
  loading.value = true
  error.value = ''
  try {
    if (view === 'leaderboard') {
      const { items } = await api.leaderboard(id)
      if (current) ranks.value = items
    } else {
      const { items } = await api.submissions(id)
      if (current) submissions.value = items
    }
  } catch (e) {
    if (current) error.value = errorMessage(e)
  } finally {
    if (current) loading.value = false
  }
}, { immediate: true })
</script>

<template>
  <div v-loading="loading" :aria-busy="loading" class="competition-results">
    <el-alert v-if="error" :title="error" type="error" :closable="false" />
    <template v-else-if="!loading">
      <template v-if="compact">
        <template v-if="view === 'leaderboard'">
          <ol v-if="ranks.length" class="result-list rank-list" aria-label="竞赛排名">
            <li v-for="(rank, index) in ranks" :key="rank.user_id">
              <span class="rank-number" :aria-label="`第 ${index + 1} 名`">{{ index + 1 }}</span>
              <div class="result-row"><strong>{{ rank.display_name }}</strong><b>{{ rank.points }} 分</b></div>
              <div class="result-meta"><span>已解 {{ rank.solved }} 题</span><time :datetime="new Date(rank.last_solve).toISOString()">最后解题 {{ new Date(rank.last_solve).toLocaleString() }}</time></div>
            </li>
          </ol>
          <el-empty v-else description="暂无解题成绩" />
        </template>
        <ul v-else-if="submissions.length" class="result-list" aria-label="提交记录">
          <li v-for="submission in submissions" :key="submission.id">
            <div class="result-row"><strong>{{ submission.title }}</strong><el-tag size="small" :type="submission.correct ? 'success' : 'danger'">{{ submission.correct ? '正确' : '错误' }}</el-tag></div>
            <time class="result-meta" :datetime="new Date(submission.created_at).toISOString()">{{ new Date(submission.created_at).toLocaleString() }}</time>
          </li>
        </ul>
        <el-empty v-else description="暂无提交" />
      </template>
      <el-table v-else-if="view === 'leaderboard'" :data="ranks" empty-text="暂无解题成绩">
        <el-table-column type="index" label="排名" width="70" />
        <el-table-column prop="display_name" label="选手" min-width="100" />
        <el-table-column prop="points" label="得分" width="70" />
        <el-table-column prop="solved" label="解题数" width="80" />
        <el-table-column label="最后解题时间" min-width="160"><template #default="{ row }">{{ new Date(row.last_solve).toLocaleString() }}</template></el-table-column>
      </el-table>
      <el-table v-else :data="submissions" empty-text="暂无提交">
        <el-table-column prop="title" label="小题" min-width="110" />
        <el-table-column label="结果" width="80"><template #default="{ row }"><el-tag :type="row.correct ? 'success' : 'danger'">{{ row.correct ? '正确' : '错误' }}</el-tag></template></el-table-column>
        <el-table-column label="提交时间" min-width="160"><template #default="{ row }">{{ new Date(row.created_at).toLocaleString() }}</template></el-table-column>
      </el-table>
    </template>
  </div>
</template>

<style scoped>
.competition-results { min-height: 100px; }
.result-list { list-style: none; padding: 0; margin: 0; }
.result-list li { padding: 14px 0; }
.result-list li + li { border-top: 1px solid var(--line); }
.rank-list li { display: grid; grid-template-columns: 2.4ch minmax(0, 1fr); column-gap: 10px; }
.rank-number { grid-row: span 2; color: var(--muted); font-size: 14px; font-variant-numeric: tabular-nums; }
.result-row, .result-meta { display: flex; align-items: baseline; gap: 4px 8px; }
.result-row { justify-content: space-between; font-size: 14px; }
.result-row strong { overflow-wrap: anywhere; }
.result-row b { color: var(--accent); white-space: nowrap; }
.result-meta { flex-wrap: wrap; margin-top: 6px; font-size: 12px; color: var(--muted); }
</style>
