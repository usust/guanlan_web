import { ref, shallowRef, watch } from 'vue'
import { defineStore } from 'pinia'
import { useRoute } from 'vue-router'
import { api, errorMessage } from '../api'
import type { CompetitionListItem } from '../types'
import { useAuthStore } from './auth'

export const usePlayerActivities = defineStore('playerActivities', () => {
  const auth = useAuthStore()
  const route = useRoute()
  const items = shallowRef<CompetitionListItem[] | null>(null)
  const loading = ref(false)
  const error = ref('')

  watch([() => auth.user, () => route.path], async ([user, path], [previousUser], onCleanup) => {
    if (user !== previousUser) items.value = null
    loading.value = false
    error.value = ''
    if (!user || user.role === 'ADMIN' || !path.startsWith('/player')) return
    // Refresh progress on return to the list. Direct links to questions also need the activity names.
    if (path !== '/player' && items.value !== null) return
    let current = true
    onCleanup(() => { current = false })
    loading.value = true
    try {
      const response = await api.sets()
      if (current) items.value = response.items
    } catch (e) {
      if (current) error.value = errorMessage(e)
    } finally {
      if (current) loading.value = false
    }
  }, { immediate: true })

  return { items, loading, error }
})
