<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { errorMessage } from '../api'
import { activityKinds, catalogApi, type ArchiveInput } from '../questionResources'
import type { ChallengeSet } from '../types'

const props = defineProps<{ selectedSet?: ChallengeSet; eligibleSets?: ChallengeSet[] }>()
const emit = defineEmits<{ close: [] }>()
const router = useRouter()
const busy = ref(false)
const formError = ref('')
const mode = ref<'platform' | 'external'>(props.selectedSet || props.eligibleSets?.length ? 'platform' : 'external')
type ArchiveDraft = Omit<ArchiveInput, 'kind' | 'starts_at' | 'ends_at'> & {
  kind?: ArchiveInput['kind']
  starts_at?: string
  ends_at?: string
}
const form = ref<ArchiveDraft>({
  set_id: props.selectedSet?.id ?? '', kind: props.selectedSet ? 'COMPETITION' : undefined,
  title: '', organizer: '', notes: '', questions: [],
})

function close() {
  if (!busy.value) emit('close')
}

async function save() {
  if (busy.value) return
  busy.value = true
  formError.value = ''
  try {
    if (mode.value === 'platform' && !form.value.set_id) {
      formError.value = '请选择已结束或已关闭的活动'
      return
    }
    if (!form.value.kind) {
      formError.value = '请选择活动类型'
      return
    }
    const saved = await catalogApi.createArchive({
      ...form.value,
      kind: form.value.kind,
      set_id: mode.value === 'platform' ? form.value.set_id : '',
      questions: mode.value === 'platform' ? [] : form.value.questions,
      starts_at: Number(form.value.starts_at || 0),
      ends_at: Number(form.value.ends_at || 0),
    })
    emit('close')
    await router.push(`/admin/activity-archives/${saved.id}`)
    ElMessage.success('活动已归档')
  } catch (e) {
    formError.value = errorMessage(e)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <el-dialog :model-value="true" :before-close="close" :show-close="!busy" :close-on-press-escape="!busy" title="归档活动" width="min(680px, 94vw)" :close-on-click-modal="false">
    <el-alert v-if="formError" :title="formError" type="error" :closable="false" class="form-alert" />
    <el-form label-position="top" :disabled="busy" @submit.prevent="save">
      <el-form-item v-if="!selectedSet" label="活动来源">
        <el-radio-group v-model="mode">
          <el-radio value="platform">平台活动</el-radio>
          <el-radio value="external">手工登记</el-radio>
        </el-radio-group>
      </el-form-item>
      <el-form-item v-if="selectedSet" label="活动名称">{{ selectedSet.title }}</el-form-item>
      <el-form-item v-else-if="mode === 'platform'" label="已结束或已关闭的活动" required>
        <el-select v-model="form.set_id" filterable no-data-text="暂无可归档的平台活动">
          <el-option v-for="set in eligibleSets" :key="set.id" :value="set.id" :label="set.title" />
        </el-select>
      </el-form-item>
      <el-form-item v-else label="活动名称" required><el-input v-model="form.title" maxlength="200" /></el-form-item>
      <el-form-item label="类型" required>
        <el-select v-model="form.kind">
          <el-option v-for="(label, value) in activityKinds" :key="value" :value="value" :label="label" />
        </el-select>
      </el-form-item>
      <template v-if="mode === 'external'">
        <el-form-item label="开始时间" required><el-date-picker v-model="form.starts_at" type="datetime" value-format="x" /></el-form-item>
        <el-form-item label="结束时间" required><el-date-picker v-model="form.ends_at" type="datetime" value-format="x" /></el-form-item>
      </template>
      <el-form-item label="主办方"><el-input v-model="form.organizer" maxlength="200" /></el-form-item>
      <el-form-item label="备注"><el-input v-model="form.notes" type="textarea" :rows="2" /></el-form-item>
      <div v-if="mode === 'external'" class="archive-question-editor">
        <div v-for="(question, index) in form.questions" :key="index" class="archive-question-row">
          <el-input v-model="question.title" :aria-label="`第 ${index + 1} 题名称`" placeholder="当时题名" maxlength="200" />
          <el-input-number :model-value="question.points ?? undefined" :min="0" :precision="0" :controls="false" :aria-label="`第 ${index + 1} 题分值`" placeholder="分值" @update:model-value="question.points = $event ?? null" />
          <el-button text type="danger" @click="form.questions.splice(index, 1)">移除</el-button>
        </div>
        <el-button :disabled="form.questions.length >= 500" @click="form.questions.push({ title: '', points: null })">添加用题</el-button>
      </div>
      <el-button :disabled="busy" @click="close">取消</el-button>
      <el-button type="primary" native-type="submit" :loading="busy">保存归档</el-button>
    </el-form>
  </el-dialog>
</template>

<style scoped>
.archive-question-editor { display: grid; justify-items: start; gap: 8px; margin-bottom: 18px; }
.archive-question-row { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; width: 100%; }
.archive-question-row .el-input { flex: 1 0 160px; }
.archive-question-row .el-input-number { width: 105px; }
</style>
