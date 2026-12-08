<script setup lang="ts">
import { computed, nextTick, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import type { FormInstance, FormRules } from 'element-plus'
import { ArrowRight, Warning } from '@element-plus/icons-vue'
import { api, ApiError, errorMessage } from '../api'
import { registrationPasswordRequirements, usernameFormatRule, usernameHint } from '../accountValidation'
import { useAuthStore } from '../stores/auth'
import { homeFor } from '../router/access'

import GlassLandscape from '../components/GlassLandscape.vue'
import PlatformMark from '../components/PlatformMark.vue'
import { platform } from '../stores/platform'

const auth = useAuthStore()
const router = useRouter()
const formRef = ref<FormInstance>()
const registering = ref(false)
const form = reactive({ username: '', realName: '', organization: '', password: '', confirmPassword: '' })
const passwordError = ref('')
const passwordRequirements = computed(() => registrationPasswordRequirements(form.password))
const rules = computed<FormRules>(() => ({
  username: [
    { required: true, whitespace: true, message: '请输入用户名', trigger: 'blur' },
    ...(registering.value ? [usernameFormatRule] : []),
  ],
  realName: [{ type: 'string', required: true, max: 64, transform: (value: string) => value.trim(), message: '请输入姓名，最多 64 个字符', trigger: 'blur' }],
  organization: [{ type: 'string', required: true, max: 128, transform: (value: string) => value.trim(), message: '请输入所属单位，最多 128 个字符', trigger: 'blur' }],
  password: [
    { required: true, message: '请输入密码', trigger: registering.value ? ['blur', 'change'] : 'blur' },
    ...(registering.value ? [{ validator: () => passwordRequirements.value.every(rule => rule.met), message: '请满足下方的密码要求', trigger: ['blur', 'change'] }] : []),
  ],
  confirmPassword: [
    { required: true, message: '请再次输入密码', trigger: ['blur', 'change'] },
    { validator: (_rule: unknown, value: string) => !value || value === form.password, message: '两次输入的密码不一致', trigger: ['blur', 'change'] },
  ],
}))
const submitting = ref(false)
const error = ref('')
const success = ref('')

watch(() => form.password, () => {
  passwordError.value = ''
  if (registering.value && form.confirmPassword) formRef.value?.validateField('confirmPassword').catch(() => {})
})

async function switchMode(): Promise<void> {
  if (submitting.value) return
  registering.value = !registering.value
  passwordError.value = ''
  form.password = ''
  form.confirmPassword = ''
  error.value = ''
  success.value = ''
  await nextTick()
  formRef.value?.clearValidate()
}

async function submit(): Promise<void> {
  if (submitting.value || auth.initializing) return
  submitting.value = true
  passwordError.value = ''
  try {
    if (!(await formRef.value?.validate().catch(() => false))) return
    error.value = ''
    success.value = ''
    if (registering.value) {
      const { user } = await api.register({ username: form.username.trim(), real_name: form.realName.trim(), organization: form.organization.trim(), password: form.password })
      form.username = user.username
      form.realName = ''
      form.organization = ''
      form.password = ''
      form.confirmPassword = ''
      registering.value = false
      success.value = '注册成功，请登录。'
      await nextTick()
      formRef.value?.clearValidate()
    } else {
      await auth.login(form.username.trim(), form.password)
      form.password = ''
      await router.replace(homeFor(auth.user))
    }
  } catch (cause) {
    if (cause instanceof ApiError && cause.code === 'WEAK_PASSWORD') {
      passwordError.value = cause.message
    } else {
      error.value = errorMessage(cause)
    }
  } finally {
    submitting.value = false
  }
}

async function retrySession(): Promise<void> {
  await auth.initialize(true)
  if (auth.user) await router.replace(homeFor(auth.user))
}
</script>

<template>
  <section class="login-layout">
    <GlassLandscape />
    <section class="login-card" :class="{ 'registration-card': registering }" :aria-label="registering ? '注册账号' : '登录账号'">
      <div class="login-brand"><PlatformMark /><span>{{ platform.name }}</span></div>
      <div class="auth-mode" role="group" aria-label="账号操作" :class="{ registering }">
        <button type="button" :aria-pressed="!registering" :disabled="submitting" @click="registering && switchMode()">登录</button>
        <button type="button" :aria-pressed="registering" :disabled="submitting" @click="!registering && switchMode()">注册</button>
      </div>
      <el-alert v-if="error" :title="error" type="error" :closable="false" show-icon class="form-alert" />
      <el-alert v-if="success" :title="success" type="success" :closable="false" show-icon class="form-alert" />
      <el-form ref="formRef" :model="form" :rules="rules" :validate-on-rule-change="false" label-position="top" hide-required-asterisk @submit.prevent="submit">
        <el-form-item label="用户名" for="auth-username" prop="username">
          <el-input v-model="form.username" id="auth-username" name="username" autocomplete="username" :placeholder="registering ? usernameHint : undefined" :disabled="submitting" />
        </el-form-item>
        <div v-if="registering" class="registration-profile">
          <el-form-item label="姓名" for="auth-real-name" prop="realName">
            <el-input v-model="form.realName" id="auth-real-name" name="real-name" autocomplete="name" :disabled="submitting" />
          </el-form-item>
          <el-form-item label="所属单位" for="auth-organization" prop="organization">
            <el-input v-model="form.organization" id="auth-organization" name="organization" autocomplete="organization" placeholder="学校或工作单位" :disabled="submitting" />
          </el-form-item>
        </div>
        <el-form-item label="密码" for="auth-password" prop="password" :error="passwordError" :show-message="!registering || !form.password || !!passwordError">
          <el-input v-model="form.password" id="auth-password" name="password" type="password" :autocomplete="registering ? 'new-password' : 'current-password'" :aria-describedby="registering ? 'auth-password-hint' : undefined" show-password :disabled="submitting" />
          <ul v-if="registering" id="auth-password-hint" class="password-requirements" aria-label="密码要求" aria-live="polite">
            <li v-for="rule in passwordRequirements" :key="rule.label" :class="{ met: rule.met }" aria-atomic="true">
              <span role="img" :aria-label="rule.met ? '已满足' : '待满足'">{{ rule.met ? '✓' : '○' }}</span>{{ rule.label }}
            </li>
          </ul>
        </el-form-item>
        <el-collapse-transition>
          <el-form-item v-if="registering" label="确认密码" for="auth-confirm-password" prop="confirmPassword" required>
            <el-input v-model="form.confirmPassword" id="auth-confirm-password" name="confirm-password" type="password" autocomplete="new-password" show-password :disabled="submitting" />
          </el-form-item>
        </el-collapse-transition>
        <el-button class="full-width" type="primary" native-type="submit" :loading="submitting" :disabled="auth.initializing">{{ registering ? '注册账号' : '登录' }}</el-button>
      </el-form>
      <div v-if="auth.initializationError || auth.initializing" class="session-status">
        <details v-if="auth.initializationError" class="session-details">
          <summary><Warning aria-hidden="true" />无法验证登录状态<ArrowRight class="disclosure" aria-hidden="true" /></summary>
          <p>{{ auth.initializationError }}</p>
        </details>
        <span v-else class="session-pending" role="status">正在验证登录状态…</span>
        <button type="button" class="session-retry" aria-label="重新验证登录状态" :disabled="auth.initializing || submitting" @click="retrySession">重试</button>
      </div>
    </section>
  </section>
</template>

<style scoped>
.login-layout { position: relative; isolation: isolate; display: grid; place-items: center; min-height: 100dvh; padding: 32px 18px; }
.login-card { position: relative; width: min(100%, 384px); padding: 34px clamp(22px, 4vw, 36px) 36px; text-align: center; border: 1px solid var(--glass-edge); border-radius: 28px; background: var(--glass); -webkit-backdrop-filter: var(--blur); backdrop-filter: var(--blur); box-shadow: inset 0 1px 0 #fff, 0 16px 60px -18px #35436a47; }
.login-brand { --mark-size: 32px; display: flex; justify-content: center; align-items: center; gap: 9px; margin-bottom: 18px; font-weight: 600; overflow-wrap: anywhere; }
.registration-card { width: min(100%, 460px); }
.registration-profile { display: grid; grid-template-columns: minmax(0, 2fr) minmax(0, 3fr); gap: 0 14px; }
.registration-card :deep(.el-form-item__error) { position: static; }
.password-requirements { display: flex; flex-wrap: wrap; gap: 4px 12px; width: 100%; padding: 0; margin: 6px 0 0; list-style: none; color: var(--muted); font-size: 12px; line-height: 1.5; }
.password-requirements li { display: inline-flex; align-items: center; gap: 4px; }
.password-requirements .met { color: var(--el-color-success); }
@media (max-width: 440px) { .registration-profile { grid-template-columns: 1fr; } }
.auth-mode { position: relative; display: grid; grid-template-columns: 1fr 1fr; padding: 3px; margin-bottom: 23px; border-radius: 12px; background: #2b3d7110; box-shadow: inset 0 1px 2px #303d5e0c; }
.auth-mode::before { content: ''; position: absolute; top: 3px; bottom: 3px; left: 3px; width: calc(50% - 3px); z-index: 0; border-radius: 9px; background: #fff; box-shadow: 0 1px 4px #3d4c6f26; transition: transform var(--motion-panel); }
.auth-mode.registering::before { transform: translateX(100%); }
.auth-mode button { z-index: 1; padding: 7px; border: 0; border-radius: 9px; background: transparent; color: var(--muted); cursor: pointer; font: inherit; font-size: 14px; }
.auth-mode button[aria-pressed="true"] { color: var(--accent); font-weight: 600; }
.login-card .el-form { text-align: left; }
.login-card .el-alert { margin-bottom: 16px; text-align: left; }
.login-card :deep(.el-input__wrapper) { min-height: 42px; background: #ffffffd9; }
.login-card .full-width { height: 43px; margin-top: 4px; }
.session-status { display: grid; grid-template-columns: minmax(0, 1fr) auto; align-items: start; gap: 12px; margin-top: 20px; padding-top: 14px; border-top: 1px solid var(--line); color: var(--muted); text-align: left; font-size: 13px; line-height: 1.5; }
.session-details summary, .session-pending { display: flex; align-items: center; gap: 6px; min-height: 28px; }
.session-details summary { width: fit-content; border-radius: 4px; cursor: pointer; list-style: none; }
.session-details summary::-webkit-details-marker { display: none; }
.session-details summary:hover { color: var(--ink); }
.session-details summary:focus-visible { outline: 2px solid var(--accent); outline-offset: 3px; }
.session-details svg { flex: none; width: 15px; height: 15px; }
.session-details .disclosure { width: 10px; height: 10px; transition: transform var(--motion-fast); }
.session-details[open] .disclosure { transform: rotate(90deg); }
.session-details p { margin: 4px 0 0; font-size: 12px; overflow-wrap: anywhere; }
.session-retry { min-height: 28px; padding: 2px 12px; border: 1px solid var(--line); border-radius: 7px; background: var(--glass); box-shadow: 0 1px 2px #29365612; color: var(--accent); font: inherit; font-weight: 500; cursor: pointer; }
.session-retry:hover:enabled { background: var(--surface); }
.session-retry:active:enabled { background: var(--selection); }
.session-retry:disabled { opacity: .55; cursor: default; }
</style>
