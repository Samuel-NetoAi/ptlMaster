'use client'

import { Field } from '@/components/ui/Field'

export interface ContentMetadataValues {
  participants: string
  producers: string
  production_company: string
  rating_descriptors: string
  rating_reason: string
}

export function ContentMetadataFields({ value, onChange }: {
  value: ContentMetadataValues
  onChange: (key: keyof ContentMetadataValues, value: string) => void
}) {
  return <>
    <Field label="Participantes (separados por vírgula)">
      <input value={value.participants} onChange={(e) => onChange('participants', e.target.value)} />
    </Field>
    <Field label="Produtores (separados por vírgula)">
      <input value={value.producers} onChange={(e) => onChange('producers', e.target.value)} />
    </Field>
    <Field label="Empresa produtora">
      <input value={value.production_company} maxLength={255} onChange={(e) => onChange('production_company', e.target.value)} />
    </Field>
    <Field label="Conteúdos da classificação (separados por vírgula)">
      <input value={value.rating_descriptors} onChange={(e) => onChange('rating_descriptors', e.target.value)} placeholder="Ex.: violência, linguagem imprópria" />
    </Field>
    <Field label="Justificativa da classificação">
      <textarea value={value.rating_reason} maxLength={5000} rows={4} onChange={(e) => onChange('rating_reason', e.target.value)} placeholder="Informe os motivos da classificação deste conteúdo." />
    </Field>
  </>
}
