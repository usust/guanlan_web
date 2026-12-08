import { reactive } from 'vue'
import { request } from '../api'

export interface PlatformBranding { name: string; description: string; icon: string }
export interface DockerSettings { port_start: number; port_end: number; duration_minutes: number }
export interface PlatformSettings {
  docker_settings: DockerSettings
  branding: PlatformBranding
  root: string
  platform_id: string
  paths: Record<string, string>
  config_file: string
  listen: string
  allowed_origin: string
  secure_cookie: boolean
  docker_endpoint: string
  docker_auto_start?: boolean
  runtime_public_host: string
  min_free_bytes: number
}
export const platform = reactive<PlatformBranding>({ name: '观澜', description: '观水有术，必观其澜。', icon: '' })
export async function loadPlatform(): Promise<void> {
  Object.assign(platform, await request<PlatformBranding>('/platform'))
}
