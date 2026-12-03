export default function Loading() {
  return (
    <div className="space-y-6 animate-pulse">
      <div className="flex items-center justify-between">
        <div className="space-y-2">
          <div className="h-6 w-44 rounded bg-[#EAEAEA]" />
          <div className="h-3 w-28 rounded bg-[#EAEAEA]/50" />
        </div>
        <div className="h-9 w-36 rounded bg-[#EAEAEA]" />
      </div>
      <div className="h-px bg-[#EAEAEA]" />
      <div className="space-y-2">
        {Array.from({ length: 8 }).map((_, i) => (
          <div key={i} className="flex gap-4 rounded-[5px] bg-[#FAFAF8] px-4 py-3">
            <div className="h-4 w-48 rounded bg-[#EAEAEA]" />
            <div className="h-4 w-16 rounded bg-[#EAEAEA]/60" />
            <div className="h-4 w-10 rounded bg-[#EAEAEA]/60" />
            <div className="ml-auto h-4 w-20 rounded bg-[#EAEAEA]/40" />
          </div>
        ))}
      </div>
    </div>
  )
}
