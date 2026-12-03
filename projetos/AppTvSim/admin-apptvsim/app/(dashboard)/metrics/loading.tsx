export default function Loading() {
  return (
    <div className="space-y-8 animate-pulse">
      <div className="h-6 w-32 rounded bg-[#EAEAEA]" />
      <div className="grid grid-cols-2 gap-4 sm:grid-cols-3 lg:grid-cols-5">
        {Array.from({ length: 5 }).map((_, i) => (
          <div key={i} className="rounded-lg border border-[#EAEAEA] bg-white px-5 py-4 space-y-2">
            <div className="h-3 w-24 rounded bg-[#EAEAEA]" />
            <div className="h-7 w-16 rounded bg-[#EAEAEA]/60" />
          </div>
        ))}
      </div>
      <div className="grid grid-cols-2 gap-4 sm:grid-cols-3">
        {Array.from({ length: 3 }).map((_, i) => (
          <div key={i} className="rounded-lg border border-[#EAEAEA] bg-white px-5 py-4 space-y-2">
            <div className="h-3 w-28 rounded bg-[#EAEAEA]" />
            <div className="h-7 w-20 rounded bg-[#EAEAEA]/60" />
          </div>
        ))}
      </div>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <div className="h-48 rounded-lg bg-white border border-[#EAEAEA]" />
        <div className="h-48 rounded-lg bg-white border border-[#EAEAEA]" />
      </div>
    </div>
  )
}
