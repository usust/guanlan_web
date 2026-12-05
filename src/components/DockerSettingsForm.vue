<script setup lang="ts">
import { ref } from 'vue'
import { ElMessage } from 'element-plus'
import { request, errorMessage } from '../api'
import type { DockerSettings } from '../stores/platform'

const props = defineProps<{ settings: DockerSettings }>()
const emit = defineEmits<{ saved: [settings: DockerSettings] }>()
const customRange = ref(props.settings.port_start > 0)
const portStart = ref<number | undefined>(props.settings.port_start || undefined)
const portEnd = ref<number | undefined>(props.settings.port_end || undefined)
const minutes = ref<number | undefined>(props.settings.duration_minutes)
const saving = ref(false)

async function save() {
  if (saving.value) return
  if (customRange.value && (!portStart.value || !portEnd.value || portStart.value > portEnd.value)) {
    ElMessage.warning('请填写完整的端口范围，结束端口须大于或等于起始端口。')
    return
  }
  if (!minutes.value || minutes.value < 1) { ElMessage.warning('运行时长至少为 1 分钟。'); return }
  const settings = { port_start: customRange.value ? portStart.value : 0, port_end: customRange.value ? portEnd.value : 0, duration_minutes: minutes.value }
  saving.value = true
  try {
    const result = await request<DockerSettings>('/admin/platform-settings/docker', { method: 'PUT', body: JSON.stringify(settings) })
    emit('saved', result)
    ElMessage.success('Docker 配置已保存')
  } catch (e) { ElMessage.error(errorMessage(e)) }
  finally { saving.value = false }
}
</script>

<template>
  <el-form label-position="top" :disabled="saving" @submit.prevent="save">
    <el-form-item label="宿主机映射端口">
      <el-radio-group v-model="customRange" aria-label="端口分配方式">
        <el-radio-button :value="false">Docker 自动分配</el-radio-button>
        <el-radio-button :value="true">指定范围</el-radio-button>
      </el-radio-group>
    </el-form-item>
    <el-form-item v-if="customRange" label="端口范围（含两端）">
      <div class="docker-setting-values">
        <el-input-number v-model="portStart" aria-label="起始端口" placeholder="起始端口" :min="1" :max="65535" :precision="0" />
        <span>至</span>
        <el-input-number v-model="portEnd" aria-label="结束端口" placeholder="结束端口" :min="1" :max="65535" :precision="0" />
      </div>
    </el-form-item>
    <el-form-item label="默认运行时长">
      <div class="docker-setting-values">
        <el-input-number v-model="minutes" aria-label="默认运行分钟数" :min="1" :precision="0" /><span>分钟</span>
      </div>
    </el-form-item>
    <p>新建实例使用以上配置。每次续时增加一个默认时长，最晚到竞赛结束。</p>
    <el-button type="primary" native-type="submit" :loading="saving">保存 Docker 配置</el-button>
  </el-form>
</template>

<style scoped>
.docker-setting-values { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
p { color: var(--el-text-color-secondary); margin: 0 0 16px; }
</style>
