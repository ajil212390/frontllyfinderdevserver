from rest_framework import serializers
from .models import Commitment, GlobalProduct, Products, Productcategory, Productunit, Company, CompanyImage, Companycategory
from .models import EndUser  # add EndUser to the existing import line

class EndUserSerializer(serializers.ModelSerializer):
    class Meta:
        model = EndUser
        fields = '__all__'

class ProductCategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Productcategory
        fields = '__all__'

class ProductUnitSerializer(serializers.ModelSerializer):
    class Meta:
        model = Productunit
        fields = '__all__'

class CompanyCategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Companycategory
        fields = '__all__'

from django.conf import settings
from drf_spectacular.utils import extend_schema_serializer, OpenApiExample


def _build_image_field_url(obj, field_name, request=None):
    """Build an absolute media URL for an ImageField on a model instance."""
    if not obj:
        return None
    raw_path = getattr(obj, field_name, None)
    if not raw_path:
        return None
    path = str(raw_path).strip()
    if not path:
        return None
    if path.startswith('http://') or path.startswith('https://'):
        return path
    relative_url = f"{settings.MEDIA_URL}{path.lstrip('/')}"
    return request.build_absolute_uri(relative_url) if request is not None else relative_url


def build_company_logo_url(company, request=None):
    """Build an absolute URL for Company.companylogopath when present."""
    return _build_image_field_url(company, 'companylogopath', request)


def build_company_images(company, request=None):
    """Return ordered list of gallery images ({id, url}) for a Company."""
    if not company:
        return []
    items = []
    try:
        rows = CompanyImage.objects.filter(company=company).order_by('id')
        for row in rows:
            url = _build_image_field_url(row, 'imagepath', request)
            if url:
                items.append({'id': row.id, 'url': url})
    except Exception:
        # Resilient fallback if the table has not been migrated yet.
        return []
    return items


def build_supplier_logo_url(supplier_user, request=None):
    """Build an absolute URL for Supplieruser.supplierlogopath when present."""
    return _build_image_field_url(supplier_user, 'supplierlogopath', request)


def build_product_photo_urls(raw_path, request=None):
    """Build resolved media URLs for a comma-separated product photo path string."""
    if not raw_path:
        return []
    paths = str(raw_path).split(',')
    urls = []
    for path in paths:
        path = path.strip()
        if not path:
            continue
        if path.startswith('http://') or path.startswith('https://'):
            urls.append(path)
            continue
        if path.startswith('products/'):
            path = path.replace('products/', '', 1)
        rel = f"{settings.MEDIA_URL}{path.lstrip('/')}"
        urls.append(request.build_absolute_uri(rel) if request is not None else rel)
    return urls


@extend_schema_serializer(
    examples=[
        OpenApiExample(
            'Company Example',
            value={
                "companyname": "Acme Corp",
                "companyphonenumber": 9876543210,
                "companylocation": "New York",
                "companyaddress": "123 Business St",
                "categoryid": 1
            }
        )
    ]
)
class CompanySerializer(serializers.ModelSerializer):
    companylogourl = serializers.SerializerMethodField()
    companyimages = serializers.SerializerMethodField()
    companyphotourls = serializers.SerializerMethodField()

    class Meta:
        model = Company
        fields = '__all__'

    def get_companylogourl(self, obj):
        return build_company_logo_url(obj, self.context.get('request'))

    def get_companyimages(self, obj):
        return build_company_images(obj, self.context.get('request'))

    def get_companyphotourls(self, obj):
        return [item['url'] for item in build_company_images(obj, self.context.get('request'))]

class ProductSerializer(serializers.ModelSerializer):
    productid = serializers.IntegerField(source='global_product_id', read_only=True)
    productname = serializers.CharField(source='global_product_name')
    productprice = serializers.DecimalField(max_digits=18, decimal_places=2, read_only=True, default=0)
    productcategoryid = serializers.PrimaryKeyRelatedField(
        source='category',
        queryset=Productcategory.objects.all(),
    )
    productunitid = serializers.PrimaryKeyRelatedField(
        source='unit',
        queryset=Productunit.objects.all(),
    )
    categoryname = serializers.CharField(source='category.productcategoryname', read_only=True)
    unitname = serializers.CharField(source='unit.productunitname', read_only=True)
    companyid = serializers.SerializerMethodField()
    companyname = serializers.CharField(read_only=True, default='')
    userid = serializers.SerializerMethodField()
    dateadded = serializers.SerializerMethodField()
    createdat = serializers.DateTimeField(source='created_at', read_only=True)
    addtype = serializers.CharField(read_only=True, default='Global')
    productphotourl = serializers.SerializerMethodField()
    productphotopath = serializers.CharField(
        source='product_image',
        required=False,
        allow_blank=True,
        allow_null=True,
    )

    class Meta:
        model = GlobalProduct
        fields = [
            'productid',
            'productname',
            'productprice',
            'productcategoryid',
            'productunitid',
            'categoryname',
            'unitname',
            'companyid',
            'companyname',
            'userid',
            'dateadded',
            'createdat',
            'addtype',
            'productphotopath',
            'productphotourl',
        ]

    def get_productphotourl(self, obj):
        return build_product_photo_urls(obj.product_image, self.context.get('request'))

    def get_companyid(self, obj):
        return None

    def get_userid(self, obj):
        return None

    def get_dateadded(self, obj):
        return None


class CommitmentSerializer(serializers.ModelSerializer):
    id = serializers.IntegerField(source='commitment_id', read_only=True)

    class Meta:
        model = Commitment
        fields = [
            'id',
            'commitment_id',
            'bill_no',
            'bill_id',
            'company_id',
            'supplier_id',
            'previous_due_date',
            'new_due_date',
            'extension_days',
            'narration',
            'created_at',
            'updated_at',
        ]
