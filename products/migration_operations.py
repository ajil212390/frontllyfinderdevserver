from django.db import migrations, models, router


class AddFieldIfMissing(migrations.AddField):
    def database_forwards(self, app_label, schema_editor, from_state, to_state):
        model = to_state.apps.get_model(app_label, self.model_name)
        if not router.allow_migrate_model(schema_editor.connection.alias, model):
            return

        field = model._meta.get_field(self.name)
        with schema_editor.connection.cursor() as cursor:
            columns = schema_editor.connection.introspection.get_table_description(
                cursor, model._meta.db_table
            )

        if field.column not in {column.name for column in columns}:
            super().database_forwards(app_label, schema_editor, from_state, to_state)


class CreateModelIfMissing(migrations.CreateModel):
    def database_forwards(self, app_label, schema_editor, from_state, to_state):
        model = to_state.apps.get_model(app_label, self.name)
        if not router.allow_migrate_model(schema_editor.connection.alias, model):
            return

        existing_tables = {
            table.casefold()
            for table in schema_editor.connection.introspection.table_names()
        }
        table_name = model._meta.db_table
        if table_name.casefold() not in existing_tables:
            super().database_forwards(app_label, schema_editor, from_state, to_state)
            return

        with schema_editor.connection.cursor() as cursor:
            columns = schema_editor.connection.introspection.get_table_description(
                cursor, table_name
            )
        existing_columns = {column.name.casefold() for column in columns}
        missing_columns = sorted(
            field.column
            for field in model._meta.local_fields
            if field.column.casefold() not in existing_columns
        )
        if missing_columns:
            raise RuntimeError(
                f"Cannot apply {app_label}.{self.name}: table '{table_name}' already "
                f"exists but is missing expected columns {missing_columns}. "
                "The existing table uses a different schema and must be reconciled "
                "before applying this migration."
            )


def verify_redesigned_product_schema(apps, schema_editor):
    model_names = (
        'GlobalProduct',
        'SupplierCatalogProduct',
        'CompanySupplierMapping',
        'MappingProduct',
    )
    existing_tables = {
        table.casefold(): table
        for table in schema_editor.connection.introspection.table_names()
    }

    for model_name in model_names:
        model = apps.get_model('products', model_name)
        table_name = existing_tables.get(model._meta.db_table.casefold())
        if not table_name:
            raise RuntimeError(
                f"Required SQL 0018 table '{model._meta.db_table}' is missing. "
                "Apply sql_0018_redesign_four_table_architecture.sql before "
                "running this Django migration."
            )

        with schema_editor.connection.cursor() as cursor:
            columns = schema_editor.connection.introspection.get_table_description(
                cursor, table_name
            )
        existing_columns = {column.name.casefold() for column in columns}
        missing_columns = sorted(
            field.column
            for field in model._meta.local_fields
            if field.column.casefold() not in existing_columns
        )
        if missing_columns:
            raise RuntimeError(
                f"SQL 0018 table '{table_name}' is missing columns expected by "
                f"Django model '{model_name}': {missing_columns}."
            )


def ensure_supplier_logo_column(apps, schema_editor):
    model = apps.get_model('products', 'Supplieruser')
    table_name = model._meta.db_table
    with schema_editor.connection.cursor() as cursor:
        existing_tables = {
            table.casefold(): table
            for table in schema_editor.connection.introspection.table_names()
        }
        actual_table = existing_tables.get(table_name.casefold())
        if not actual_table:
            raise RuntimeError(
                f"Required supplier table '{table_name}' is missing."
            )
        columns = schema_editor.connection.introspection.get_table_description(
            cursor, actual_table
        )

    field = models.ImageField(
        blank=True,
        db_column='supplierlogopath',
        max_length=2000,
        null=True,
        upload_to='supplier_logos/',
    )
    field.set_attributes_from_name('supplierlogopath')
    field.model = model
    if field.column.casefold() not in {column.name.casefold() for column in columns}:
        schema_editor.add_field(model, field)
