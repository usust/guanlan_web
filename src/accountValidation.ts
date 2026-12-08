export const usernameHint = '3–64 位英文字母、数字或下划线'
export const usernameFormatRule = {
  pattern: /^[A-Za-z0-9_]{3,64}$/,
  transform: (value: string) => value.trim(),
  message: `用户名须为 ${usernameHint}`,
  trigger: ['change', 'blur'],
}

const encoder = new TextEncoder()

export function registrationPasswordRequirements(password: string) {
  const tooLong = encoder.encode(password).length > 128
  return [
    { label: tooLong ? '密码过长，请缩短' : '至少 8 位', met: !tooLong && [...password].length >= 8 },
    { label: '数字', met: /[0-9]/.test(password) },
    { label: '小写字母', met: /[a-z]/.test(password) },
    { label: '大写字母', met: /[A-Z]/.test(password) },
  ]
}
