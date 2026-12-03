'use client'

import { useEffect, useRef, useState } from 'react'

export function SearchInput({
  initialValue = '',
  placeholder,
  onDebouncedChange,
  debounceMs = 300,
  className,
}: {
  initialValue?: string
  placeholder?: string
  onDebouncedChange: (value: string) => void
  debounceMs?: number
  className?: string
}) {
  const [value, setValue] = useState(initialValue)
  const skipNext = useRef(true)

  useEffect(() => {
    if (skipNext.current) {
      skipNext.current = false
      return
    }
    const t = setTimeout(() => onDebouncedChange(value), debounceMs)
    return () => clearTimeout(t)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value])

  return (
    <input
      value={value}
      onChange={(e) => setValue(e.target.value)}
      placeholder={placeholder}
      className={className}
    />
  )
}
